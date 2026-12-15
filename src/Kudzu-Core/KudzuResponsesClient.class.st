"
I talk to an API that follows Open Responses, the open specification of OpenAI's Responses API: POST /responses with input items, answered with output items. OpenAI, DeepSeek and others serve it. KudzuResponsesClient openAI and deepseek are the shared clients of those two, configured once (an API key, or the environment variable named by apiKeyVariable); a model on one is made with KudzuOpenResponsesModel deepseekPro or named:client:. For any other provider make a KudzuResponsesClient with its baseUrl and apiKeyVariable, and a KudzuOpenResponsesModel on it. The name, token limit and reasoning effort belong to the model, not to me.

The agent speaks the Messages API, so I translate both ways. Requests: the system prompt becomes the instructions; text, tool_use and tool_result blocks become message, function_call and function_call_output items; tools become function tools. Replies: output items become content blocks, and the response's status becomes a stop reason. Output items with no Messages API counterpart, such as reasoning, are kept in the conversation as blocks of their own (type responses_item) and sent back as they came. Reasoning comes back with its encrypted content, so that nothing has to be stored on the provider's side.

Open Responses has no tool search, so I can't defer tools; the agent sends them all loaded. A tool the agent redefines in a system message (tool_addition blocks, see KudzuAgent>>updateTools) is redefined in the tools list instead, and the model is told so where the system message was.

Providers cache prompts by prefix on their own; I don't mark breakpoints.
"
Class {
	#name : 'KudzuResponsesClient',
	#superclass : 'KudzuClient',
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'shared clients' }
KudzuResponsesClient class >> deepseek [
	"The shared client for DeepSeek, with the API key in the DEEPSEEK_API_KEY environment variable."

	^ self sharedAt: #deepseek ifAbsentPut: [ self newDeepseek ]
]

{ #category : 'instance creation' }
KudzuResponsesClient class >> newDeepseek [

	^ self new
		  baseUrl: 'https://api.deepseek.com/v1';
		  apiKeyVariable: 'DEEPSEEK_API_KEY';
		  yourself
]

{ #category : 'shared clients' }
KudzuResponsesClient class >> openAI [
	"The shared client for OpenAI, with the API key in the OPENAI_API_KEY environment variable."

	^ self sharedAt: #openAI ifAbsentPut: [ self new ]
]

{ #category : 'accessing' }
KudzuResponsesClient >> apiName [

	^ 'Responses API'
]

{ #category : 'translating' }
KudzuResponsesClient >> blocksFromOutput: outputItems [
	"Answer the content blocks, in the shape of the Messages API, of a response's output items."

	| blocks |
	blocks := OrderedCollection new.
	outputItems do: [ :item |
			| type |
			type := item at: 'type' ifAbsent: [ nil ].
			type = 'message'
				ifTrue: [
						(item at: 'content' ifAbsent: [ #(  ) ]) do: [ :part |
								(part at: 'type' ifAbsent: [ nil ]) = 'output_text' ifTrue: [
									blocks add: (self textBlock: (part at: 'text')) ] ] ]
				ifFalse: [
						type = 'function_call'
							ifTrue: [ blocks add: (self toolUseFrom: item) ]
							ifFalse: [
									blocks add: (Dictionary new
											 at: 'type' put: 'responses_item';
											 at: 'item' put: item;
											 yourself) ] ] ].
	^ blocks asArray
]

{ #category : 'requesting' }
KudzuResponsesClient >> complete: messages system: systemText tools: toolSpecs betas: betaNames for: aModel [
	"Send one request to the Responses API and answer its reply translated to the Messages API. betaNames are ignored: the one the agent uses, inline tools, is done here by redefining tools in the tools list."

	| body tools |
	tools := self functionToolsFrom: toolSpecs redefinedIn: messages.
	body := Dictionary new
		        at: 'model' put: aModel name;
		        at: 'instructions' put: systemText;
		        at: 'input' put: (self inputFrom: messages);
		        at: 'max_output_tokens' put: aModel maxTokens;
		        at: 'store' put: false;
		        at: 'include' put: #( 'reasoning.encrypted_content' );
		        yourself.
	tools isEmpty ifFalse: [ body at: 'tools' put: tools ].
	aModel reasoningEffort ifNotNil: [ :effort |
			body at: 'reasoning' put: (Dictionary new
					 at: 'effort' put: effort;
					 yourself) ].
	^ self
		  replyFrom:
			  (self post: body to: '/responses' headers: (Dictionary new
					    at: 'Authorization' put: 'Bearer ' , self apiKey;
					    yourself))
		  for: aModel
]

{ #category : 'translating' }
KudzuResponsesClient >> contentBlocksOf: aMessage [

	| content |
	content := aMessage at: 'content'.
	^ content isString
		  ifTrue: [ { (self textBlock: content) } ]
		  ifFalse: [ content asArray ]
]

{ #category : 'translating' }
KudzuResponsesClient >> functionCallFrom: aToolUse [
	"The arguments go back as the model wrote them, if they are known, rather than as they encode again."

	^ Dictionary new
		  at: 'type' put: 'function_call';
		  at: 'call_id' put: (aToolUse at: 'id');
		  at: 'name' put: (aToolUse at: 'name');
		  at: 'arguments' put: (aToolUse at: 'arguments' ifAbsent: [
					   STONJSON toString:
							   (aToolUse at: 'input' ifAbsent: [ Dictionary new ]) ]);
		  yourself
]

{ #category : 'translating' }
KudzuResponsesClient >> functionCallOutputFrom: aToolResult [
	"Responses have no is_error, so an error says so in its text."

	| content |
	content := aToolResult at: 'content' ifAbsent: [ '' ].
	content isString ifFalse: [
			content := String lf join:
				           ((content select: [ :block |
					             (block at: 'type') = 'text' ]) collect: [ :block |
					            block at: 'text' ]) ].
	(aToolResult at: 'is_error' ifAbsent: [ false ]) ifTrue: [
		content := 'Error: ' , content ].
	^ Dictionary new
		  at: 'type' put: 'function_call_output';
		  at: 'call_id' put: (aToolResult at: 'tool_use_id');
		  at: 'output' put: content;
		  yourself
]

{ #category : 'translating' }
KudzuResponsesClient >> functionToolFrom: aToolSpec [

	^ Dictionary new
		  at: 'type' put: 'function';
		  at: 'name' put: (aToolSpec at: 'name');
		  at: 'description'
		  put: (aToolSpec at: 'description' ifAbsent: [ '' ]);
		  at: 'parameters' put: (aToolSpec at: 'input_schema');
		  yourself
]

{ #category : 'translating' }
KudzuResponsesClient >> functionToolsFrom: toolSpecs redefinedIn: messages [
	"Answer toolSpecs as function tools, in the same order, with the newest definition of each tool that the system messages in messages redefine. Server tools (those with a type, such as tool search) have no counterpart and are left out; deferred tools are sent loaded."

	| tools |
	tools := OrderedCollection new.
	toolSpecs do: [ :spec |
			(spec includesKey: 'type') ifFalse: [
				tools add: (self functionToolFrom: spec) ] ].
	(self redefinitionsIn: messages) do: [ :spec |
			| index |
			index := tools findFirst: [ :tool |
				         (tool at: 'name') = (spec at: 'name') ].
			index = 0
				ifTrue: [ tools add: (self functionToolFrom: spec) ]
				ifFalse: [ tools at: index put: (self functionToolFrom: spec) ] ].
	^ tools asArray
]

{ #category : 'translating' }
KudzuResponsesClient >> hasRefusalIn: outputItems [

	^ outputItems anySatisfy: [ :item |
			  (item at: 'type' ifAbsent: [ nil ]) = 'message' and: [
					  (item at: 'content' ifAbsent: [ #(  ) ]) anySatisfy: [ :part |
						  (part at: 'type' ifAbsent: [ nil ]) = 'refusal' ] ] ]
]

{ #category : 'initialization' }
KudzuResponsesClient >> initialize [

	super initialize.
	apiKeyVariable := 'OPENAI_API_KEY'.
	baseUrl := 'https://api.openai.com/v1'
]

{ #category : 'translating' }
KudzuResponsesClient >> inputFrom: messages [
	"Answer the input items for a conversation in the shape of the Messages API. Consecutive text blocks of a message make one message item."

	| items texts flush |
	items := OrderedCollection new.
	messages do: [ :message |
			| role |
			role := message at: 'role'.
			texts := OrderedCollection new.
			flush := [
				         texts isEmpty ifFalse: [
						         items add: (self messageItem: role texts: texts).
						         texts := OrderedCollection new ] ].
			role = 'system'
				ifTrue: [ items add: (self noteForSystemMessage: message) ]
				ifFalse: [
						(self contentBlocksOf: message) do: [ :block |
								| type |
								type := block at: 'type'.
								type = 'text'
									ifTrue: [ texts add: (block at: 'text') ]
									ifFalse: [
											flush value.
											type = 'tool_use' ifTrue: [
												items add: (self functionCallFrom: block) ].
											type = 'tool_result' ifTrue: [
												items add: (self functionCallOutputFrom: block) ].
											type = 'responses_item' ifTrue: [
												items add: (block at: 'item') ] ] ].
						flush value ] ].
	^ items asArray
]

{ #category : 'translating' }
KudzuResponsesClient >> messageItem: role texts: texts [

	| partType |
	partType := role = 'assistant'
		            ifTrue: [ 'output_text' ]
		            ifFalse: [ 'input_text' ].
	^ Dictionary new
		  at: 'type' put: 'message';
		  at: 'role' put: role;
		  at: 'content' put: (texts collect: [ :text |
						   Dictionary new
							   at: 'type' put: partType;
							   at: 'text' put: text;
							   yourself ]) asArray;
		  yourself
]

{ #category : 'translating' }
KudzuResponsesClient >> noteForSystemMessage: aMessage [
	"A system message redefines tools (see KudzuAgent>>updateTools). The new definitions are in the tools list (see functionToolsFrom:redefinedIn:); here the model is told that they changed. Any text in the message is passed on as it is."

	| names texts |
	names := OrderedCollection new.
	texts := OrderedCollection new.
	(self contentBlocksOf: aMessage) do: [ :block |
			(block at: 'type') = 'tool_addition' ifTrue: [
				names add: (((block at: 'tool') at: 'definition') at: 'name') ].
			(block at: 'type') = 'text' ifTrue: [
				texts add: (block at: 'text') ] ].
	names isEmpty ifFalse: [
			texts addFirst:
				'The definitions of these tools changed: ' , (', ' join: names)
				, '. Your tools list has the new ones.' ].
	^ self messageItem: 'developer' texts: texts
]

{ #category : 'translating' }
KudzuResponsesClient >> redefinitionsIn: messages [
	"Answer the tool definitions in the system messages of messages, oldest first."

	| specs |
	specs := OrderedCollection new.
	messages do: [ :message |
			(message at: 'role') = 'system' ifTrue: [
					(self contentBlocksOf: message) do: [ :block |
							(block at: 'type') = 'tool_addition' ifTrue: [
								specs add: ((block at: 'tool') at: 'definition') ] ] ] ].
	^ specs
]

{ #category : 'translating' }
KudzuResponsesClient >> replyFrom: aResponse for: aModel [
	"Answer a response of the Responses API as the Messages API would have answered it."

	| status output content reason stopReason |
	status := aResponse at: 'status' ifAbsent: [ 'completed' ].
	status = 'failed' ifTrue: [ ^ self signalFailure: aResponse ].
	output := aResponse at: 'output' ifAbsent: [ #(  ) ].
	content := self blocksFromOutput: output.
	reason := status = 'incomplete'
		          ifTrue: [
				          (aResponse at: 'incomplete_details' ifAbsent: [ nil ])
					          ifNil: [ nil ]
					          ifNotNil: [ :details |
					          details at: 'reason' ifAbsent: [ nil ] ] ]
		          ifFalse: [ nil ].
	stopReason := reason = 'max_output_tokens'
		              ifTrue: [ 'max_tokens' ]
		              ifFalse: [
				              (reason = 'content_filter' or: [
					               self hasRefusalIn: output ])
					              ifTrue: [ 'refusal' ]
					              ifFalse: [
							              (content anySatisfy: [ :block |
								               (block at: 'type') = 'tool_use' ])
								              ifTrue: [ 'tool_use' ]
								              ifFalse: [ 'end_turn' ] ] ].
	^ Dictionary new
		  at: 'id' put: (aResponse at: 'id' ifAbsent: [ nil ]);
		  at: 'role' put: 'assistant';
		  at: 'model'
		  put: (aResponse at: 'model' ifAbsent: [ aModel name ]);
		  at: 'content' put: content;
		  at: 'stop_reason' put: stopReason;
		  at: 'usage' put: (aResponse at: 'usage' ifAbsent: [ nil ]);
		  yourself
]

{ #category : 'private' }
KudzuResponsesClient >> signalFailure: aResponse [
	"A response that failed after the request was accepted. Server errors and rate limits may succeed on a later try, so they get the status codes that the agent retries."

	| error code |
	error := aResponse at: 'error' ifAbsent: [ nil ].
	error isDictionary ifFalse: [ error := Dictionary new ].
	code := error at: 'code' ifAbsent: [ nil ].
	^ KudzuApiError new
		  statusCode: (code = 'rate_limit_exceeded'
				   ifTrue: [ 429 ]
				   ifFalse: [
						   code = 'server_error'
							   ifTrue: [ 500 ]
							   ifFalse: [ 400 ] ]);
		  signal: self apiName , ' error (response failed): '
			  , (error at: 'message' ifAbsent: [ aResponse printString ])
]

{ #category : 'translating' }
KudzuResponsesClient >> textBlock: aString [

	^ Dictionary new
		  at: 'type' put: 'text';
		  at: 'text' put: aString;
		  yourself
]

{ #category : 'translating' }
KudzuResponsesClient >> toolUseFrom: aFunctionCall [
	"Answer a tool_use block for a function call. It keeps the arguments as the model wrote them, to send them back unchanged. Arguments that are not a JSON object (a reply cut off part-way, say) give an empty input and are not kept."

	| arguments input block |
	arguments := aFunctionCall at: 'arguments' ifAbsent: [ '{}' ].
	input := [ STONJSON fromString: arguments ]
		         on: Error
		         do: [ :ex | nil ].
	block := Dictionary new
		         at: 'type' put: 'tool_use';
		         at: 'id' put: (aFunctionCall at: 'call_id');
		         at: 'name' put: (aFunctionCall at: 'name');
		         yourself.
	input isDictionary
		ifTrue: [ block at: 'arguments' put: arguments ]
		ifFalse: [ input := Dictionary new ].
	block at: 'input' put: input.
	^ block
]
