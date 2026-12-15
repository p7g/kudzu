"
I run whole agent turns with a KudzuResponsesClient against a scripted stand-in for an Open Responses API, served by Zinc on a free local port.

Each entry of my script is a block that takes the decoded request body and answers the output items of the response, or a whole response as a Dictionary with an object key. I check every request the way the API would: the path and headers, that the tools are function tools, and that every function_call is answered by a function_call_output.
"
Class {
	#name : 'KudzuResponsesClientTest',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'agent',
		'script',
		'requests',
		'events',
		'listener'
	],
	#category : 'Kudzu-Tests',
	#package : 'Kudzu-Tests'
}

{ #category : 'helpers' }
KudzuResponsesClientTest >> assertWellFormed: aRequest [

	| body input asked answered |
	self assert: aRequest uri pathPrintString equals: '/v1/responses'.
	self
		assert: (aRequest headers at: 'Authorization')
		equals: 'Bearer sk-test'.
	body := self bodyOf: aRequest.
	self assert: (body at: 'model') equals: agent model name.
	self assert: (body at: 'max_output_tokens') isInteger.
	self assert: (body at: 'store') equals: false.
	self assert: (body at: 'instructions') isString.
	(body at: 'tools') do: [ :tool |
			self assert: (tool at: 'type') equals: 'function'.
			self deny: (tool includesKey: 'defer_loading').
			self assert: ((tool at: 'parameters') at: 'type') equals: 'object' ].
	input := body at: 'input'.
	asked := (input select: [ :item |
		          (item at: 'type') = 'function_call' ]) collect: [ :item |
		         item at: 'call_id' ].
	answered := (input select: [ :item |
		             (item at: 'type') = 'function_call_output' ]) collect: [
		            :item | item at: 'call_id' ].
	self assert: answered asSet equals: asked asSet
]

{ #category : 'helpers' }
KudzuResponsesClientTest >> bodyOf: aRequest [

	^ STONJSON fromString: aRequest contents
]

{ #category : 'helpers' }
KudzuResponsesClientTest >> compileGrownTool: aDescription [

	KudzuToolbox
		compile: 'kzTestTool: input

	<kudzuTool: ''kz_test_tool'' description: ''' , aDescription
			, ''' parameters: #(  )>
	^ ''tested'''
		classified: '*Kudzu-Tests'
]

{ #category : 'helpers' }
KudzuResponsesClientTest >> eventsOfKind: aSymbol [

	self assert: (agent waitForListener: listener seconds: 5).
	^ (events select: [ :each | each key = aSymbol ]) collect: [ :each |
		  each value ]
]

{ #category : 'helpers' }
KudzuResponsesClientTest >> functionCall: anInteger name: aString arguments: argumentsJson [

	^ Dictionary new
		  at: 'type' put: 'function_call';
		  at: 'id' put: 'fc_' , anInteger printString;
		  at: 'call_id' put: 'call_' , anInteger printString;
		  at: 'name' put: aString;
		  at: 'arguments' put: argumentsJson;
		  at: 'status' put: 'completed';
		  yourself
]

{ #category : 'helpers' }
KudzuResponsesClientTest >> itemsOf: aBody type: aString [

	^ (aBody at: 'input') select: [ :item | (item at: 'type') = aString ]
]

{ #category : 'helpers' }
KudzuResponsesClientTest >> message: aString [

	^ Dictionary new
		  at: 'type' put: 'message';
		  at: 'role' put: 'assistant';
		  at: 'status' put: 'completed';
		  at: 'content' put: { (Dictionary new
				   at: 'type' put: 'output_text';
				   at: 'text' put: aString;
				   at: 'annotations' put: #(  );
				   yourself) };
		  yourself
]

{ #category : 'helpers' }
KudzuResponsesClientTest >> reasoning: aString [

	^ Dictionary new
		  at: 'type' put: 'reasoning';
		  at: 'id' put: 'rs_1';
		  at: 'summary' put: #(  );
		  at: 'content' put: { (Dictionary new
				   at: 'type' put: 'reasoning_text';
				   at: 'text' put: aString;
				   yourself) };
		  at: 'encrypted_content' put: 'opaque';
		  yourself
]

{ #category : 'helpers' }
KudzuResponsesClientTest >> respondTo: aRequest [

	| body reply |
	requests add: aRequest.
	body := self bodyOf: aRequest.
	script isEmpty ifTrue: [
			^ self
				  respondWithStatus: 400
				  error: 'The test script has no more replies.' ].
	reply := [ script removeFirst value: body ]
		         on: Error , TestFailure
		         do: [ :ex |
				         ^ self
					           respondWithStatus: 400
					           error: 'The test script failed: ' , ex description ].
	(reply isDictionary and: [ reply includesKey: 'object' ]) ifFalse: [
			reply := Dictionary new
				         at: 'object' put: 'response';
				         at: 'status' put: 'completed';
				         at: 'output' put: reply;
				         yourself ].
	reply
		at: 'id' put: 'resp_' , requests size printString;
		at: 'model' put: (body at: 'model').
	^ ZnResponse ok: (ZnEntity
			   with: (STONJSON toString: reply)
			   type: ZnMimeType applicationJson)
]

{ #category : 'helpers' }
KudzuResponsesClientTest >> respondWithStatus: anInteger error: aString [

	| response |
	response := ZnResponse statusCode: anInteger.
	response entity: (ZnEntity
			 with: (STONJSON toString: (Dictionary new
						   at: 'error' put: (Dictionary new
								    at: 'type' put: 'invalid_request_error';
								    at: 'message' put: aString;
								    yourself);
						   yourself))
			 type: ZnMimeType applicationJson).
	^ response
]

{ #category : 'running' }
KudzuResponsesClientTest >> setUp [

	super setUp.
	requests := OrderedCollection new.
	script := OrderedCollection new.
	events := OrderedCollection new.
	server := ZnServer on: 0.
	server onRequestRespond: [ :request | self respondTo: request ].
	server start.
	agent := KudzuAgent model: (KudzuOpenResponsesModel
			          named: 'test-model'
			          client: (KudzuResponsesClient new
					           baseUrl:
						           'http://127.0.0.1:' , server port printString , '/v1';
					           apiKey: 'sk-test';
					           yourself)).
	agent retryDelays: #( 0.01 0.01 ).
	listener := agent addListener: [ :kind :text |
		            events add: kind -> text ]
]

{ #category : 'helpers' }
KudzuResponsesClientTest >> statusIncludes: aString [

	^ (self eventsOfKind: #status) anySatisfy: [ :text |
		  text includesSubstring: aString ]
]

{ #category : 'running' }
KudzuResponsesClientTest >> tearDown [

	agent reset.
	server stop.
	(KudzuToolbox includesSelector: #kzTestTool:) ifTrue: [
		KudzuToolbox removeSelector: #kzTestTool: ].
	super tearDown
]

{ #category : 'tests' }
KudzuResponsesClientTest >> testChangedToolIsRedefinedInTheToolsList [
	"Without inline tools, a changed tool is redefined in the tools list itself, and the model is told where the agent's system message is."

	self compileGrownTool: 'One.'.
	script
		add: [ :body |
				self compileGrownTool: 'Two.'.
				{ (self
					 functionCall: 1
					 name: 'eval'
					 arguments: '{"code": "3 + 4"}') } ];
		add: [ :body |
				| tool last |
				tool := (body at: 'tools') detect: [ :each |
						        (each at: 'name') = 'kz_test_tool' ].
				self assert: (tool at: 'description') equals: 'Two.'.
				self
					assert: ((body at: 'tools') collect: [ :each | each at: 'name' ])
					equals:
						(((self bodyOf: requests first) at: 'tools') collect: [ :each |
								 each at: 'name' ]).
				last := (body at: 'input') last.
				self assert: (last at: 'role') equals: 'developer'.
				self assert:
						(((last at: 'content') first at: 'text') includesSubstring:
								 'kz_test_tool').
				{ (self message: 'Done.') } ].
	agent runTurn: 'Go.'.
	self assert: script isEmpty.
	requests do: [ :request | self assertWellFormed: request ].
	self assert: (self statusIncludes: 'Redefined kz_test_tool')
]

{ #category : 'tests' }
KudzuResponsesClientTest >> testCutOffFunctionCallIsNotRun [

	script
		add: [ :body |
				Dictionary new
					at: 'object' put: 'response';
					at: 'status' put: 'incomplete';
					at: 'incomplete_details' put: (Dictionary new
							 at: 'reason' put: 'max_output_tokens';
							 yourself);
					at: 'output'
					put:
					{ (self functionCall: 1 name: 'eval' arguments: '{"code": "3 +') };
					yourself ];
		add: [ :body |
				| call output |
				call := (self itemsOf: body type: 'function_call') first.
				self assert: (call at: 'arguments') equals: '{}'.
				output := (self itemsOf: body type: 'function_call_output') first.
				self assert: ((output at: 'output') beginsWith: 'Error: Not run').
				{ (self message: 'Sorry.') } ].
	agent runTurn: 'Add.'.
	self assert: script isEmpty.
	self assert: agent jobs isEmpty.
	requests do: [ :request | self assertWellFormed: request ]
]

{ #category : 'tests' }
KudzuResponsesClientTest >> testFailedResponseEndsTurn [

	script add: [ :body |
			Dictionary new
				at: 'object' put: 'response';
				at: 'status' put: 'failed';
				at: 'error' put: (Dictionary new
						 at: 'code' put: 'invalid_prompt';
						 at: 'message' put: 'Something is wrong.';
						 yourself);
				at: 'output' put: #(  );
				yourself ].
	agent runTurn: 'Hello'.
	self assert: requests size equals: 1.
	self assert: ((self eventsOfKind: #error) anySatisfy: [ :text |
			 text includesSubstring: 'Something is wrong.' ])
]

{ #category : 'tests' }
KudzuResponsesClientTest >> testModelSettingsGoInTheRequest [
	"The model's name, token limit and reasoning effort are sent with each request, and they are the model's, not the client's."

	| body |
	agent model
		maxTokens: 123;
		reasoningEffort: 'low'.
	script add: [ :b | { (self message: 'Hi.') } ].
	agent runTurn: 'Hi.'.
	body := self bodyOf: requests first.
	self assert: (body at: 'model') equals: 'test-model'.
	self assert: (body at: 'max_output_tokens') equals: 123.
	self assert: ((body at: 'reasoning') at: 'effort') equals: 'low'
]

{ #category : 'tests' }
KudzuResponsesClientTest >> testNewToolIsLoaded [
	"Without tool search, a tool grown during a conversation is added to the end of the tools list, loaded."

	script
		add: [ :body |
				self compileGrownTool: 'Answer tested.'.
				{ (self
					 functionCall: 1
					 name: 'eval'
					 arguments: '{"code": "3 + 4"}') } ];
		add: [ :body |
				| tools |
				tools := body at: 'tools'.
				self
					assert: tools allButLast
					equals: ((self bodyOf: requests first) at: 'tools').
				self assert: (tools last at: 'name') equals: 'kz_test_tool'.
				self assert:
						((((body at: 'input') last at: 'content') first at: 'text')
							 includesSubstring:
								 'New tools in your tools list: kz_test_tool').
				{ (self functionCall: 2 name: 'kz_test_tool' arguments: '{}') } ];
		add: [ :body |
				self
					assert:
						((self itemsOf: body type: 'function_call_output') last at:
								 'output')
					equals: 'tested'.
				{ (self message: 'Done.') } ].
	agent runTurn: 'Grow.'.
	self assert: script isEmpty.
	requests do: [ :request | self assertWellFormed: request ].
	self assert: (self statusIncludes: 'New tool kz_test_tool')
]

{ #category : 'tests' }
KudzuResponsesClientTest >> testNoToolSearch [
	"Open Responses has no tool search: there is no tool search tool, and the system prompt doesn't send the model looking for one."

	agent loadedToolLimit: 0.
	self compileGrownTool: 'One.'.
	script add: [ :body | { (self message: 'Hi.') } ].
	agent runTurn: 'Hi.'.
	self assertWellFormed: requests first.
	self deny:
		(((self bodyOf: requests first) at: 'tools') anySatisfy: [ :tool |
			 (tool at: 'name') = 'tool_search_tool_bm25' ]).
	self assert:
		(((self bodyOf: requests first) at: 'tools') anySatisfy: [ :tool |
			 (tool at: 'name') = 'kz_test_tool' ]).
	self deny: (((self bodyOf: requests first) at: 'instructions')
			 includesSubstring: 'tool_search')
]

{ #category : 'tests' }
KudzuResponsesClientTest >> testRetriesRateLimit [

	| count |
	count := 0.
	server onRequestRespond: [ :request |
			count := count + 1.
			count = 1
				ifTrue: [ self respondWithStatus: 429 error: 'Slow down.' ]
				ifFalse: [ self respondTo: request ] ].
	script add: [ :body | { (self message: 'Hi.') } ].
	agent runTurn: 'Hello'.
	self assert: count equals: 2.
	self
		assert: (self eventsOfKind: #assistant)
		equals: #( 'Hi.' ) asOrderedCollection.
	self assert: (self statusIncludes: 'Responses API error (HTTP 429)')
]

{ #category : 'tests' }
KudzuResponsesClientTest >> testToolCallRoundTrip [
	"A function call runs as a tool. The next request sends back the reasoning and the call as they came, then the call's output, then the user's text and the model's answer as messages."

	script
		add: [ :body |
				| input |
				input := body at: 'input'.
				self assert: input size equals: 1.
				self assert: (input first at: 'role') equals: 'user'.
				self
					assert: ((input first at: 'content') first at: 'text')
					equals: 'Add.'.
				self
					assert: (body at: 'include')
					equals: #( 'reasoning.encrypted_content' ).
				{
					(self reasoning: 'Use eval.').
					(self message: 'Adding.').
					(self functionCall: 1 name: 'eval' arguments: '{"code": "3 + 4"}') } ];
		add: [ :body |
				| input |
				input := body at: 'input'.
				self
					assert: (input collect: [ :item | item at: 'type' ]) asArray
					equals:
						#( 'message' 'reasoning' 'message' 'function_call'
						   'function_call_output' ).
				self
					assert: (input second at: 'encrypted_content')
					equals: 'opaque'.
				self assert: (input third at: 'role') equals: 'assistant'.
				self
					assert: ((input third at: 'content') first at: 'type')
					equals: 'output_text'.
				self
					assert: (input fourth at: 'arguments')
					equals: '{"code": "3 + 4"}'.
				self assert: (input fifth at: 'call_id') equals: 'call_1'.
				self
					assert:
						((input fifth at: 'output') includesSubstring: 'Result: 7')
					equals: true.
				{ (self message: 'Seven.') } ].
	agent runTurn: 'Add.'.
	self assert: script isEmpty.
	requests do: [ :request | self assertWellFormed: request ].
	self
		assert: (self eventsOfKind: #assistant) asArray
		equals: #( 'Adding.' 'Seven.' ).
	self assert: (agent jobAt: 1) result equals: 7
]
