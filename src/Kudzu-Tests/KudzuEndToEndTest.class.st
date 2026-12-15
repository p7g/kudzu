"
I run whole agent turns against a scripted stand-in for the Anthropic Messages API, served by Zinc on a free local port, so the real HTTP client, JSON encoding, agent loop, tools and jobs all take part.

Each entry of my script is a block that takes the decoded request body and answers the content blocks of the model's reply. I also check every request the way the real API would: headers, model, tools, alternating roles, the cache breakpoint, and that every tool_use is answered by a tool_result.
"
Class {
	#name : 'KudzuEndToEndTest',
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
KudzuEndToEndTest >> assertWellFormed: aRequest [
	"Check one request the way the Messages API would."

	| body messages roles breakpoints |
	self assert: aRequest uri pathPrintString equals: '/v1/messages'.
	self assert: (aRequest headers at: 'x-api-key') equals: 'sk-test'.
	self
		assert: (aRequest headers at: 'anthropic-version')
		equals: '2023-06-01'.
	body := self bodyOf: aRequest.
	self assert: (body at: 'model') equals: agent model name.
	self assert: (body at: 'max_tokens') isInteger.
	self deny: ((self systemTextOf: body) includes: Character cr).
	self assert:
		(((body at: 'tools') collect: [ :tool | tool at: 'name' ])
			 includesAll: #( 'eval' 'stack' 'frame' 'restart_frame' )).
	"Server tools (tool search) have a type and no input schema."
	(body at: 'tools') do: [ :tool |
			(tool includesKey: 'type') ifFalse: [
				self
					assert: ((tool at: 'input_schema') at: 'type')
					equals: 'object' ] ].
	messages := body at: 'messages'.
	roles := messages collect: [ :message | message at: 'role' ].
	self assert: roles first equals: 'user'.
	roles overlappingPairsDo: [ :a :b | self deny: a equals: b ].
	"A system message follows a user message, and is last or followed by the model's reply."
	roles withIndexDo: [ :role :index |
			role = 'system' ifTrue: [
					self assert: (roles at: index - 1) equals: 'user'.
					index < roles size ifTrue: [
						self assert: (roles at: index + 1) equals: 'assistant' ] ] ].
	(messages anySatisfy: [ :message |
			 (message at: 'role') = 'system' and: [
					 (message at: 'content') isString not and: [
							 (message at: 'content') anySatisfy: [ :block |
								 (block at: 'type') = 'tool_addition' ] ] ] ]) ifTrue: [
			self assert:
				((aRequest headers at: 'anthropic-beta' ifAbsent: [ '' ])
					 includesSubstring: 'inline-tools-2026-09-15') ].
	self assert:
		((messages last at: 'content') last includesKey: 'cache_control').
	breakpoints := (messages flatCollect: [ :message |
			                (message at: 'content') isString
				                ifTrue: [ #(  ) ]
				                ifFalse: [ message at: 'content' ] ]) count: [
		               :block | block includesKey: 'cache_control' ].
	self assert: breakpoints equals: 1.
	messages withIndexDo: [ :message :index |
			(message at: 'role') = 'assistant' ifTrue: [
					| asked answered |
					asked := ((message at: 'content') select: [ :block |
						          (block at: 'type') = 'tool_use' ]) collect: [ :block |
						         block at: 'id' ].
					answered := index < messages size
						            ifTrue: [
								            (((messages at: index + 1) at: 'content') select: [
									             :block | (block at: 'type') = 'tool_result' ])
									            collect: [ :block | block at: 'tool_use_id' ] ]
						            ifFalse: [ #(  ) ].
					self assert: answered asSet equals: asked asSet ] ]
]

{ #category : 'helpers' }
KudzuEndToEndTest >> bodyOf: aRequest [

	^ STONJSON fromString: aRequest contents
]

{ #category : 'helpers' }
KudzuEndToEndTest >> compileGrownTool: aDescription [
	"Grow a tool the way the agent would: a KudzuToolbox method in an extension protocol of another package."

	KudzuToolbox
		compile: 'kzTestTool: input

	<kudzuTool: ''kz_test_tool'' description: ''' , aDescription
			, ''' parameters: #(  )>
	^ ''tested'''
		classified: '*Kudzu-Tests'
]

{ #category : 'helpers' }
KudzuEndToEndTest >> eventsOfKind: aSymbol [
	"Listeners run in processes of their own, so let mine catch up first."

	self assert: (agent waitForListener: listener seconds: 5).
	^ (events select: [ :each | each key = aSymbol ]) collect: [ :each |
		  each value ]
]

{ #category : 'helpers' }
KudzuEndToEndTest >> frameNumberOf: aString in: aStack [
	"Answer the number of the frame whose line in aStack mentions aString."

	| line |
	line := aStack lines detect: [ :each |
		        each includesSubstring: aString ].
	^ (line copyUpTo: $.) trimBoth asInteger
]

{ #category : 'helpers' }
KudzuEndToEndTest >> lastToolResultsOf: aBody [

	^ ((aBody at: 'messages') last at: 'content') select: [ :block |
		  (block at: 'type') = 'tool_result' ]
]

{ #category : 'helpers' }
KudzuEndToEndTest >> reply: contentBlocks stopReason: aString [

	^ Dictionary new
		  at: 'content' put: contentBlocks;
		  at: 'stop_reason' put: aString;
		  yourself
]

{ #category : 'helpers' }
KudzuEndToEndTest >> respondTo: aRequest [

	| body content stopReason reply |
	requests add: aRequest.
	body := self bodyOf: aRequest.
	script isEmpty ifTrue: [
		^ self respondWithError: 'The test script has no more replies.' ].
	"A failed assertion in the script must not look like a server error, which the agent would retry."
	content := [ script removeFirst value: body ]
		           on: Error , TestFailure
		           do: [ :ex |
			           ^ self respondWithError:
				             'The test script failed: ' , ex description ].
	"An entry can answer a Dictionary with content and stop_reason, to choose the stop reason."
	content isDictionary ifTrue: [
			stopReason := content at: 'stop_reason'.
			content := content at: 'content' ].
	reply := Dictionary new
		         at: 'id' put: 'msg_' , requests size printString;
		         at: 'type' put: 'message';
		         at: 'role' put: 'assistant';
		         at: 'model' put: (body at: 'model');
		         at: 'content' put: content;
		         at: 'stop_reason' put: (stopReason ifNil: [
						          (content anySatisfy: [ :block |
								           (block at: 'type' ifAbsent: [ nil ]) = 'tool_use' ])
							          ifTrue: [ 'tool_use' ]
							          ifFalse: [ 'end_turn' ] ]);
		         yourself.
	^ ZnResponse ok: (ZnEntity
			   with: (STONJSON toString: reply)
			   type: ZnMimeType applicationJson)
]

{ #category : 'helpers' }
KudzuEndToEndTest >> respondWithError: aString [

	^ self respondWithStatus: 400 error: aString
]

{ #category : 'helpers' }
KudzuEndToEndTest >> respondWithStatus: anInteger error: aString [

	| response |
	response := ZnResponse statusCode: anInteger.
	response entity: (ZnEntity
			 with: (STONJSON toString: (Dictionary new
						   at: 'type' put: 'error';
						   at: 'error' put: (Dictionary new
								    at: 'type' put: 'invalid_request_error';
								    at: 'message' put: aString;
								    yourself);
						   yourself))
			 type: ZnMimeType applicationJson).
	^ response
]

{ #category : 'helpers' }
KudzuEndToEndTest >> restoreTarget [

	KudzuTestTarget
		compile: 'compute

	^ 1 / 0'
		classified: 'computing'
]

{ #category : 'running' }
KudzuEndToEndTest >> setUp [

	super setUp.
	requests := OrderedCollection new.
	script := OrderedCollection new.
	events := OrderedCollection new.
	server := ZnServer on: 0.
	server onRequestRespond: [ :request | self respondTo: request ].
	server start.
	agent := KudzuAgent model: (KudzuClaudeModel
			          named: 'test-model'
			          client: (KudzuAnthropicClient new
					           baseUrl: 'http://127.0.0.1:' , server port printString;
					           apiKey: 'sk-test';
					           yourself)).
	agent retryDelays: #( 0.01 0.01 ).
	listener := agent addListener: [ :kind :text |
		            events add: kind -> text ]
]

{ #category : 'helpers' }
KudzuEndToEndTest >> statusIncludes: aString [

	^ (self eventsOfKind: #status) anySatisfy: [ :text |
		  text includesSubstring: aString ]
]

{ #category : 'helpers' }
KudzuEndToEndTest >> systemTextOf: aBody [

	| system |
	system := aBody at: 'system'.
	^ system isString
		  ifTrue: [ system ]
		  ifFalse: [
		  '' join: (system collect: [ :block | block at: 'text' ]) ]
]

{ #category : 'running' }
KudzuEndToEndTest >> tearDown [

	agent reset.
	server stop.
	self restoreTarget.
	(KudzuToolbox includesSelector: #kzTestTool:) ifTrue: [
		KudzuToolbox removeSelector: #kzTestTool: ].
	super tearDown
]

{ #category : 'tests' }
KudzuEndToEndTest >> testApiErrorEndsTurn [

	server onRequestRespond: [ :request |
			requests add: request.
			self respondWithError: 'messages: something is wrong' ].
	agent runTurn: 'Hello'.
	self assert: requests size equals: 1.
	self assert: ((self eventsOfKind: #error) anySatisfy: [ :text |
				 (text includesSubstring: 'HTTP 400') and: [
					 text includesSubstring: 'something is wrong' ] ]).
	self deny: agent isBusy
]

{ #category : 'tests' }
KudzuEndToEndTest >> testChangedToolIsRedefinedInASystemMessage [
	"Thinking blocks are bound to the tools list, so a tool whose definition changes keeps its first definition there. The new one comes in a system message after the tool results."

	self compileGrownTool: 'One.'.
	script
		add: [ :body |
				self deny:
						((self toolNamed: 'kz_test_tool' in: body) includesKey:
								 'defer_loading').
				self compileGrownTool: 'Two.'.
				{ (self toolUse: 1 name: 'eval' input: { ('code' -> '3 + 4') }) } ];
		add: [ :body |
				| last |
				self
					assert: (body at: 'tools')
					equals: ((self bodyOf: requests first) at: 'tools').
				last := (body at: 'messages') last.
				self assert: (last at: 'role') equals: 'system'.
				self
					assert:
						((((last at: 'content') first at: 'tool') at: 'definition') at:
								 'description')
					equals: 'Two.'.
				{ (self text: 'Done.') } ].
	agent runTurn: 'Go.'.
	self assert: script isEmpty.
	requests do: [ :request | self assertWellFormed: request ].
	self deny: (requests first headers includesKey: 'anthropic-beta').
	self assert: (self statusIncludes: 'Redefined kz_test_tool')
]

{ #category : 'tests' }
KudzuEndToEndTest >> testCutOffTextEndsTurn [

	script add: [ :body |
			self
				reply: { (self text: 'A long answer that') }
				stopReason: 'max_tokens' ].
	agent runTurn: 'Write.'.
	self assert: requests size equals: 1.
	self assert: (self statusIncludes: 'cut off').
	self assert: (agent conversation last at: 'role') equals: 'assistant'
]

{ #category : 'tests' }
KudzuEndToEndTest >> testCutOffToolUseIsNotRun [
	"When a reply reaches max_tokens, only its last block can be incomplete. Tool calls before it run; the last one is answered with an error instead."

	script
		add: [ :body |
				self
					reply: {
							(self toolUse: 1 name: 'eval' input: { ('code' -> '3 + 4') }).
							(self
								 toolUse: 2
								 name: 'eval'
								 input: { ('code' -> 'KudzuTestTarget new answer') }) }
					stopReason: 'max_tokens' ];
		add: [ :body |
				| results |
				results := self lastToolResultsOf: body.
				self assert: results size equals: 2.
				self assert:
						((results first at: 'content') includesSubstring: 'Result: 7').
				self deny: (results first at: 'is_error').
				self assert:
						((results second at: 'content') includesSubstring: 'max_tokens').
				self assert: (results second at: 'is_error').
				{ (self text: 'Done.') } ].
	agent runTurn: 'Go.'.
	self assert: script isEmpty.
	requests do: [ :request | self assertWellFormed: request ].
	self assert: agent jobs size equals: 1.
	self assert: (self statusIncludes: 'cut off')
]

{ #category : 'tests' }
KudzuEndToEndTest >> testFixAndContinue [
	"The model runs broken code, looks at the parked stack, recompiles the broken method and restarts its frame, so the original job finishes with the fixed value."

	| frame |
	script
		add: [ :body |
				{
					(self text: 'Let me run it.').
					(self
						 toolUse: 1
						 name: 'eval'
						 input: { ('code' -> 'KudzuTestTarget new answer') }) } ];
		add: [ :body |
				| result |
				result := (self lastToolResultsOf: body) first at: 'content'.
				self assert: (result includesSubstring: 'ZeroDivide').
				{ (self toolUse: 2 name: 'stack' input: { ('job' -> 1) }) } ];
		add: [ :body |
				| stack |
				stack := (self lastToolResultsOf: body) first at: 'content'.
				self deny: (stack includes: Character cr).
				frame := self frameNumberOf: 'KudzuTestTarget>>compute' in: stack.
				{
					(self toolUse: 3 name: 'eval' input: { ('code'
							  ->
								  'KudzuTestTarget compile: ''compute ^ 42'' classified: ''computing''') }).
					(self toolUse: 4 name: 'frame' input: {
								 ('job' -> 1).
								 ('frame' -> frame) }) } ];
		add: [ :body |
				| results |
				results := self lastToolResultsOf: body.
				self assert: results size equals: 2.
				self assert:
						((results first at: 'content') includesSubstring: 'finished').
				self assert:
						((results second at: 'content') includesSubstring: 'compute').
				self assert: ((results second at: 'content') includes: $»).
				{ (self toolUse: 5 name: 'restart_frame' input: {
							 ('job' -> 1).
							 ('frame' -> frame) }) } ];
		add: [ :body |
				self assert:
						(((self lastToolResultsOf: body) first at: 'content')
							 includesSubstring: 'Result: 42').
				{ (self text: 'Fixed compute.') } ].
	agent runTurn: 'Why does KudzuTestTarget new answer fail? Fix it.'.
	self assert: script isEmpty.
	self assert: requests size equals: 5.
	requests do: [ :request | self assertWellFormed: request ].
	self assert: (self eventsOfKind: #error) isEmpty.
	self
		assert: (self eventsOfKind: #assistant) last
		equals: 'Fixed compute.'.
	self assert: (agent jobAt: 1) state equals: #finished.
	self assert: (agent jobAt: 1) result equals: 42.
	self assert: KudzuTestTarget new answer equals: 42
]

{ #category : 'tests' }
KudzuEndToEndTest >> testGivesUpAfterRetries [

	server onRequestRespond: [ :request |
			requests add: request.
			self respondWithStatus: 529 error: 'Overloaded' ].
	agent runTurn: 'Hello'.
	self assert: requests size equals: 3.
	self assert: ((self eventsOfKind: #error) anySatisfy: [ :text |
			 text includesSubstring: 'HTTP 529' ]).
	self deny: agent isBusy
]

{ #category : 'tests' }
KudzuEndToEndTest >> testJobHoldingTranscriptDoesNotStopTurn [
	"A job suspended inside the Transcript's critical section keeps its lock until it is terminated. The agent's own log listener writes to the Transcript, so it waits for the job; the turn must go on without it. The turn runs in its own process, as it does for the chat window, so that a stuck agent fails the deadline below rather than the test runner's timeout."

	| deadline |
	script
		add: [ :body |
				{ (self
					 toolUse: 1
					 name: 'eval'
					 input: { ('code' -> 'Transcript critical: [ 1 / 0 ]') }) } ];
		add: [ :body |
				self assert:
						(((self lastToolResultsOf: body) first at: 'content')
							 includesSubstring: 'ZeroDivide').
				{ (self text: 'It is suspended.') } ].
	agent ask: 'Go.'.
	deadline := Time millisecondClockValue + 5000.
	[ agent isBusy and: [ Time millisecondClockValue < deadline ] ]
		whileTrue: [ (Delay forMilliseconds: 10) wait ].
	self deny: agent isBusy.
	self assert: script isEmpty.
	self assert: (agent jobAt: 1) state equals: #suspended.
	self
		assert: (self eventsOfKind: #assistant) last
		equals: 'It is suspended.'
]

{ #category : 'tests' }
KudzuEndToEndTest >> testManyGrownToolsAreDeferred [
	"Past loadedToolLimit, grown tools start a conversation deferred. Kudzu-Core's tools never are, and tool search is there to find the deferred ones."

	| body |
	agent loadedToolLimit: 0.
	self compileGrownTool: 'One.'.
	script add: [ :each | { (self text: 'Hi.') } ].
	agent runTurn: 'Hi.'.
	body := self bodyOf: requests first.
	self assertWellFormed: requests first.
	self assert:
		((self toolNamed: 'kz_test_tool' in: body) at: 'defer_loading').
	self deny:
		((self toolNamed: 'eval' in: body) includesKey: 'defer_loading').
	self
		assert:
		((self toolNamed: 'tool_search_tool_bm25' in: body) at: 'type')
		equals: 'tool_search_tool_bm25_20251119'
]

{ #category : 'tests' }
KudzuEndToEndTest >> testModelSettingsGoInTheRequest [
	"The model's name and token limit are sent with each request."

	| body |
	agent model maxTokens: 123.
	script add: [ :b | { (self text: 'Hi.') } ].
	agent runTurn: 'Hi.'.
	body := self bodyOf: requests first.
	self assert: (body at: 'model') equals: 'test-model'.
	self assert: (body at: 'max_tokens') equals: 123
]

{ #category : 'tests' }
KudzuEndToEndTest >> testNewToolIsDeferred [
	"A tool grown during a conversation is added to the end of the tools list as a deferred tool, which leaves everything sent before it as it was."

	script
		add: [ :body |
				self compileGrownTool: 'Answer tested.'.
				{ (self toolUse: 1 name: 'eval' input: { ('code' -> '3 + 4') }) } ];
		add: [ :body |
				| tools |
				tools := body at: 'tools'.
				self
					assert: tools allButLast
					equals: ((self bodyOf: requests first) at: 'tools').
				self assert: (tools last at: 'name') equals: 'kz_test_tool'.
				self assert: (tools last at: 'defer_loading').
				{ (self toolUse: 2 name: 'kz_test_tool' input: {  }) } ];
		add: [ :body |
				self
					assert: ((self lastToolResultsOf: body) first at: 'content')
					equals: 'tested'.
				self
					assert: (body at: 'tools')
					equals: ((self bodyOf: requests second) at: 'tools').
				{ (self text: 'Done.') } ].
	agent runTurn: 'Grow.'.
	self assert: script isEmpty.
	requests do: [ :request | self assertWellFormed: request ].
	self assert: (self statusIncludes: 'New tool kz_test_tool')
]

{ #category : 'tests' }
KudzuEndToEndTest >> testPausedTurnContinues [
	"A turn that runs out of steps ends with tool results and no model reply. The next user message must join that user message rather than start a second one in a row, or the API rejects the conversation."

	agent maxStepsPerTurn: 1.
	script
		add: [ :body |
			{ (self toolUse: 1 name: 'eval' input: { ('code' -> '3 + 4') }) } ];
		add: [ :body | { (self text: 'Done.') } ].
	agent runTurn: 'Add.'.
	self assert: (self eventsOfKind: #status) notEmpty.
	agent maxStepsPerTurn: 10.
	agent runTurn: 'continue'.
	self assert: requests size equals: 2.
	requests do: [ :request | self assertWellFormed: request ]
]

{ #category : 'tests' }
KudzuEndToEndTest >> testRefusalIsNotKept [

	script add: [ :body |
		self reply: { (self text: 'Partial') } stopReason: 'refusal' ].
	agent runTurn: 'Hello'.
	self assert: agent conversation size equals: 1.
	self assert: (agent conversation last at: 'role') equals: 'user'.
	self assert: (self eventsOfKind: #assistant) isEmpty.
	self assert: (self statusIncludes: 'refusal')
]

{ #category : 'tests' }
KudzuEndToEndTest >> testResetPicksUpTools [
	"A new conversation reads the tools afresh: a tool grown during the last one is no longer deferred."

	script
		add: [ :body |
				self compileGrownTool: 'One.'.
				{ (self toolUse: 1 name: 'eval' input: { ('code' -> '3 + 4') }) } ];
		add: [ :body | { (self text: 'Done.') } ];
		add: [ :body | { (self text: 'Hi again.') } ].
	agent runTurn: 'Go.'.
	self assert:
		((self toolNamed: 'kz_test_tool' in: (self bodyOf: requests second))
			 at: 'defer_loading').
	agent reset.
	agent runTurn: 'Hi.'.
	self assert: script isEmpty.
	self deny:
		((self toolNamed: 'kz_test_tool' in: (self bodyOf: requests third))
			 includesKey: 'defer_loading')
]

{ #category : 'tests' }
KudzuEndToEndTest >> testRetriesOverloadedApi [
	"The first failure asks for a delay with Retry-After, the second leaves it to the agent's retryDelays."

	| failures |
	failures := 0.
	script add: [ :body | { (self text: 'Hi.') } ].
	server onRequestRespond: [ :request |
			failures < 2
				ifTrue: [
						| response |
						failures := failures + 1.
						requests add: request.
						response := self respondWithStatus: 529 error: 'Overloaded'.
						failures = 1 ifTrue: [
							response headers at: 'Retry-After' put: '0' ].
						response ]
				ifFalse: [ self respondTo: request ] ].
	agent runTurn: 'Hello'.
	self assert: requests size equals: 3.
	requests do: [ :request | self assertWellFormed: request ].
	self assert: (self eventsOfKind: #error) isEmpty.
	self assert: (self statusIncludes: 'Retrying in 0 s (1/2)').
	self assert: (self statusIncludes: 'Retrying in 0.01 s (2/2)').
	self assert: (self eventsOfKind: #assistant) last equals: 'Hi.'
]

{ #category : 'tests' }
KudzuEndToEndTest >> testSystemPromptIsStable [
	"The API caches requests by their prefix, so the tools and system prompt must not change between the steps of a turn."

	| first second |
	script
		add: [ :body |
			{ (self toolUse: 1 name: 'eval' input: { ('code' -> '3 + 4') }) } ];
		add: [ :body | { (self text: 'Seven.') } ].
	agent runTurn: 'Add.'.
	self assert: requests size equals: 2.
	first := self bodyOf: requests first.
	second := self bodyOf: requests second.
	self
		assert: (self systemTextOf: first)
		equals: (self systemTextOf: second).
	self assert: (first at: 'tools') equals: (second at: 'tools')
]

{ #category : 'tests' }
KudzuEndToEndTest >> testUnansweredToolChangeStaysLast [
	"A request carrying a tool change fails, so the system message with it gets no reply. The user's next text joins the user message before it, the system message stays last, and a further change is merged into it."

	self compileGrownTool: 'One.'.
	script
		add: [ :body |
				self compileGrownTool: 'Two.'.
				{ (self toolUse: 1 name: 'eval' input: { ('code' -> '3 + 4') }) } ];
		add: [ :body |
				self compileGrownTool: 'Three.'.
				self error: 'Simulated failure' ];
		add: [ :body |
				| messages last |
				messages := body at: 'messages'.
				last := messages last.
				self assert: (last at: 'role') equals: 'system'.
				self assert: (last at: 'content') size equals: 1.
				self
					assert:
						((((last at: 'content') first at: 'tool') at: 'definition') at:
								 'description')
					equals: 'Three.'.
				self
					assert:
						(((messages at: messages size - 1) at: 'content') last at:
								 'text')
					equals: 'Try again.'.
				{ (self text: 'Done.') } ].
	agent runTurn: 'Go.'.
	self assert: (self eventsOfKind: #error) notEmpty.
	agent runTurn: 'Try again.'.
	self assert: script isEmpty.
	requests do: [ :request | self assertWellFormed: request ]
]

{ #category : 'tests' }
KudzuEndToEndTest >> testUnexpectedErrorEndsTurn [
	"An error that is not one of Kudzu's own ends the turn with a short stack, instead of leaving the agent's process stuck in a debugger."

	script add: [ :body |
			{ (Dictionary new
				 at: 'text' put: 'A block with no type';
				 yourself) } ].
	agent runTurn: 'Hello'.
	self assert: ((self eventsOfKind: #error) anySatisfy: [ :text |
				 (text includesSubstring: 'KudzuAgent>>step') and: [
					 (text includes: Character cr) not ] ]).
	self deny: agent isBusy
]

{ #category : 'helpers' }
KudzuEndToEndTest >> text: aString [

	^ Dictionary new
		  at: 'type' put: 'text';
		  at: 'text' put: aString;
		  yourself
]

{ #category : 'helpers' }
KudzuEndToEndTest >> toolNamed: aString in: aBody [

	^ (aBody at: 'tools') detect: [ :tool | (tool at: 'name') = aString ]
]

{ #category : 'helpers' }
KudzuEndToEndTest >> toolUse: anInteger name: aString input: associations [

	^ Dictionary new
		  at: 'type' put: 'tool_use';
		  at: 'id' put: 'toolu_' , anInteger printString;
		  at: 'name' put: aString;
		  at: 'input' put: (Dictionary newFrom: associations);
		  yourself
]
