"
I am Kudzu: an agent that lives in this image and grows by changing it.

A turn runs in its own process. Each step sends the conversation to the model, then runs the tools it asks for, until it answers without asking for any. Each step is a fresh message send, so changes to my methods take effect from the next step, even in the middle of a turn.

Code that I evaluate runs as a KudzuJob, which parks on errors instead of unwinding, so I can debug it. The tools are the methods of KudzuToolbox that carry a <kudzuTool:description:parameters:> pragma.

The system prompt and the tools list are fixed for a conversation: the model's thinking blocks are bound to both, and sending one back with either changed is rejected. So I read the system prompt once per conversation, and only add to the tools list. A tool that appears during a conversation is added as a deferred tool, which the model finds with tool search. A tool whose definition changes is redefined in a system message appended to the conversation. My reset starts a new conversation, which picks up everything as it is.

My model (a KudzuModel, which is mine alone) talks to the API through its client. I speak the Messages API to the model; a client for another API translates. Make an agent with KudzuAgent model: aModel, or KudzuAgent new for the default model. If the API has no tool search, nothing is deferred: a new tool is added loaded, and the model is told about it in a system message.

Listeners receive what happens during a turn as (kind, text) pairs, where kind is #user, #assistant, #tool, #result, #error or #status. Each is called from a process of its own, so a listener that blocks (on a lock that a suspended job holds, say) doesn't stop me.
"
Class {
	#name : 'KudzuAgent',
	#superclass : 'Object',
	#instVars : [
		'conversation',
		'jobs',
		'nextJobId',
		'listeners',
		'loopProcess',
		'maxStepsPerTurn',
		'defaultTimeout',
		'retryDelays',
		'prompt',
		'tools',
		'shownTools',
		'betas',
		'loadedToolLimit',
		'model'
	],
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'instance creation' }
KudzuAgent class >> model: aModel [
	"An agent that talks to aModel."

	^ self new
		  model: aModel;
		  yourself
]

{ #category : 'listeners' }
KudzuAgent >> addListener: aBlock [
	"aBlock takes two arguments: the kind of event and its text. It is called from a process of its own (see KudzuListener), never from mine, so it can't hold me up. Answer aBlock, which removeListener: takes."

	listeners add: (KudzuListener on: aBlock).
	^ aBlock
]

{ #category : 'conversation' }
KudzuAgent >> addUserText: aString [
	"Add the user's text to the conversation. If the previous turn was interrupted after the model asked for tools, answer those tool calls first, since the API requires it."

	| content last trailing |
	"A system message sent with a request that got no reply must stay last, or be followed by a reply. Nothing was bound to it, so take it off, add the user's text, and put it back."
	trailing := OrderedCollection new.
	[
		conversation notEmpty and: [
			(conversation last at: 'role') = 'system' ] ] whileTrue: [
		trailing addFirst: conversation removeLast ].
	content := OrderedCollection new.
	self pendingToolUses do: [ :use |
			content add: (self
					 toolResultFor: use
					 content: 'Interrupted before this tool call ran.'
					 isError: true) ].
	content add: (Dictionary new
			 at: 'type' put: 'text';
			 at: 'text' put: aString;
			 yourself).
	(conversation notEmpty and: [
		 (conversation last at: 'role') = 'user' ])
		ifTrue: [
				last := conversation last.
				last
					at: 'content'
					put: (self contentBlocksOf: last) , content asArray ]
		ifFalse: [
				conversation add: (Dictionary new
						 at: 'role' put: 'user';
						 at: 'content' put: content asArray;
						 yourself) ].
	conversation addAll: trailing
]

{ #category : 'interacting' }
KudzuAgent >> ask: aString [
	"Start a turn in the background and answer immediately. Follow it through a listener (the Transcript by default) or the chat window."

	self isBusy ifTrue: [
			^ KudzuError signal:
				  'Kudzu is busy with another turn. Send stop to interrupt it.' ].
	loopProcess := [
	               [ self runTurn: aString ] ensure: [
		               loopProcess := nil ] ] newProcess.
	loopProcess
		priority: Processor userSchedulingPriority;
		name: 'kudzu agent'.
	loopProcess resume
]

{ #category : 'private' }
KudzuAgent >> contentBlocksOf: aMessage [

	| content |
	content := aMessage at: 'content'.
	^ content isString
		  ifTrue: [
				  { (Dictionary new
					   at: 'type' put: 'text';
					   at: 'text' put: content;
					   yourself) } ]
		  ifFalse: [ content asArray ]
]

{ #category : 'accessing' }
KudzuAgent >> conversation [

	^ conversation
]

{ #category : 'loop' }
KudzuAgent >> cutOffToolResultFor: aToolUse [
	"The reply ended in this tool call when it reached max_tokens, so its input may be incomplete. Don't run it; tell the model, so that it can send it again."

	self emit: #tool text: (aToolUse at: 'name') , ' (not run: cut off)'.
	^ self
		  toolResultFor: aToolUse
		  content:
		  'Not run: your reply reached max_tokens while writing this tool call, so its input may be incomplete. Send it again; if it was long, split it into smaller calls.'
		  isError: true
]

{ #category : 'accessing' }
KudzuAgent >> defaultTimeout [
	"Seconds a job may run before it is suspended, unless a tool call says otherwise."

	^ defaultTimeout
]

{ #category : 'accessing' }
KudzuAgent >> defaultTimeout: seconds [

	defaultTimeout := seconds
]

{ #category : 'tools' }
KudzuAgent >> deferred: aToolSpec [

	^ aToolSpec copy
		  at: 'defer_loading' put: true;
		  yourself
]

{ #category : 'private' }
KudzuAgent >> describeError: anError [
	"Describe an error that ended a turn. Errors from Kudzu's own checks (API errors, bad job numbers) explain themselves. Anything else is probably a bug, perhaps in code I changed, so show where it happened."

	^ String streamContents: [ :stream |
			  stream << ([
				   (anError isKindOf: KudzuError)
					   ifTrue: [ anError messageText ]
					   ifFalse: [ anError description ] ]
				   on: Error
				   do: [ :ex | anError class name ]).
			  (anError isKindOf: KudzuError) ifFalse: [
					  | frames |
					  frames := [ anError signalerContext stack ]
						            on: Error
						            do: [ :ex | #(  ) ].
					  (frames first: (frames size min: 8)) do: [ :each |
							  stream
								  lf;
								  << '  ';
								  <<
									  ([ "A block's printString is its whole source; its method is enough."
										   each isBlockContext
											   ifTrue: [
												   '[] in ' , each methodClass name , '>>' , each selector ]
											   ifFalse: [ each printString ] ]
										   on: Error
										   do: [ :ex | '<frame>' ]) ] ] ]
]

{ #category : 'private' }
KudzuAgent >> describeInput: input [

	| text |
	text := (input size = 1 and: [ input includesKey: 'code' ])
		        ifTrue: [ input at: 'code' ]
		        ifFalse: [
				        [ STONJSON toString: input ]
					        on: Error
					        do: [ :ex | input printString ] ].
	^ text size > 2000
		  ifTrue: [ (text first: 2000) , '...' ]
		  ifFalse: [ text ]
]

{ #category : 'listeners' }
KudzuAgent >> emit: aKind text: aString [

	listeners copy do: [ :each | each emit: aKind text: aString ]
]

{ #category : 'initialization' }
KudzuAgent >> initialize [

	super initialize.
	model := KudzuModel default.
	conversation := OrderedCollection new.
	jobs := Dictionary new.
	nextJobId := 0.
	listeners := OrderedCollection new.
	maxStepsPerTurn := 50.
	loadedToolLimit := 10.
	defaultTimeout := 30.
	retryDelays := #( 2 4 8 16 32 ).
	self addListener: [ :kind :text | self log: kind text: text ]
]

{ #category : 'testing' }
KudzuAgent >> isBusy [

	^ loopProcess notNil and: [ loopProcess isTerminated not ]
]

{ #category : 'jobs' }
KudzuAgent >> jobAt: anId [

	^ jobs
		  at: anId asInteger
		  ifAbsent: [
		  KudzuError signal: 'No job with id ' , anId printString ]
]

{ #category : 'jobs' }
KudzuAgent >> jobs [

	^ jobs
]

{ #category : 'jobs' }
KudzuAgent >> jobsDescription [

	jobs isEmpty ifTrue: [ ^ 'No jobs.' ].
	^ String streamContents: [ :stream |
			  (jobs values asSortedCollection: [ :a :b | a id <= b id ]) do: [
					  :job |
					  stream
						  << job id printString;
						  << ' ';
						  << job state;
						  << ': ';
						  << job sourcePreview;
						  cr ] ]
]

{ #category : 'accessing' }
KudzuAgent >> loadedToolLimit [
	"At the start of a conversation, the tools I have grown are sent loaded if there are at most this many, and deferred otherwise. Kudzu-Core's own tools are always loaded."

	^ loadedToolLimit
]

{ #category : 'accessing' }
KudzuAgent >> loadedToolLimit: anInteger [

	loadedToolLimit := anInteger
]

{ #category : 'listeners' }
KudzuAgent >> log: aKind text: aString [

	Transcript
		crShow: '[kudzu ' , aKind , '] ' , aString;
		flush
]

{ #category : 'accessing' }
KudzuAgent >> maxStepsPerTurn: anInteger [

	maxStepsPerTurn := anInteger
]

{ #category : 'accessing' }
KudzuAgent >> model [
	"The model I talk to. It is mine alone: changing its settings affects no other agent."

	^ model
]

{ #category : 'accessing' }
KudzuAgent >> model: aModel [

	model := aModel
]

{ #category : 'private' }
KudzuAgent >> pendingToolUses [

	conversation isEmpty ifTrue: [ ^ #(  ) ].
	(conversation last at: 'role') = 'assistant' ifFalse: [ ^ #(  ) ].
	^ (self contentBlocksOf: conversation last) select: [ :block |
		  (block at: 'type') = 'tool_use' ]
]

{ #category : 'jobs' }
KudzuAgent >> pruneJobs [
	"Forget the oldest settled jobs. Suspended jobs stay until they are terminated."

	| settled |
	settled := (jobs values select: [ :job |
		            #( #finished #failed #terminated ) includes: job state ])
		           asSortedCollection: [ :a :b | a id <= b id ].
	[ settled size > 50 ] whileTrue: [
		jobs removeKey: settled removeFirst id ]
]

{ #category : 'listeners' }
KudzuAgent >> removeListener: aBlock [

	(listeners select: [ :each | each block == aBlock ]) do: [ :each |
			each stop.
			listeners remove: each ]
]

{ #category : 'loop' }
KudzuAgent >> request [
	"Send the conversation to the model and answer its reply. Rate limits, overload, server and network errors are retried after the delays in retryDelays, or after as long as the API asks for."

	| attempt |
	attempt := 0.
	^ [
		  model
			  complete: conversation asArray
			  system: prompt
			  tools: tools asArray
			  betas: betas asSortedCollection asArray ]
		  on: KudzuApiError , NetworkError
		  do: [ :ex |
				  | delay |
				  ((ex isKindOf: NetworkError) or: [ ex isRetryable ]) ifFalse: [
					  ex pass ].
				  attempt >= retryDelays size ifTrue: [ ex pass ].
				  attempt := attempt + 1.
				  delay := ((ex isKindOf: KudzuApiError) and: [
					            ex retryAfter notNil ])
					           ifTrue: [ ex retryAfter ]
					           ifFalse: [ retryDelays at: attempt ].
				  self
					  emit: #status
					  text:
						  'Retrying in ' , delay printString , ' s ('
						  , attempt printString , '/' , retryDelays size printString
						  , '): ' , ex messageText.
				  (Delay forMilliseconds: (delay * 1000) rounded) wait.
				  ex retry ]
]

{ #category : 'interacting' }
KudzuAgent >> reset [
	"Forget the conversation and terminate all jobs. The next conversation reads my system prompt and tools afresh."

	self stop.
	jobs do: [ :job | job terminate ].
	jobs := Dictionary new.
	conversation := OrderedCollection new.
	prompt := nil.
	tools := nil.
	shownTools := nil.
	betas := nil
]

{ #category : 'accessing' }
KudzuAgent >> retryDelays [
	"Seconds to wait before each retry of a failed request. Its size is how many times a request is retried."

	^ retryDelays
]

{ #category : 'accessing' }
KudzuAgent >> retryDelays: anArray [

	retryDelays := anArray
]

{ #category : 'jobs' }
KudzuAgent >> runJob: aBlock source: aString timeout: seconds [
	"Run aBlock as a new job and wait until it finishes, parks on an error, or times out. Answer the job."

	| job |
	nextJobId := nextJobId + 1.
	job := KudzuJob id: nextJobId source: aString block: aBlock.
	jobs at: job id put: job.
	self pruneJobs.
	job start.
	^ job waitFor: seconds
]

{ #category : 'loop' }
KudzuAgent >> runToolUse: aToolUse [
	"Run one tool call and answer its tool_result block."

	| name input output isError |
	name := aToolUse at: 'name'.
	input := aToolUse at: 'input' ifAbsent: [ Dictionary new ].
	input isDictionary ifFalse: [ input := Dictionary new ].
	self emit: #tool text: name , ' ' , (self describeInput: input).
	isError := false.
	output := [ (self toolbox run: name with: input) asString ]
		          on: Error
		          do: [ :ex |
				          isError := true.
				          ex description ].
	output isEmpty ifTrue: [ output := '(no output)' ].
	output := (self truncate: output) withUnixLineEndings.
	self emit: #result text: output.
	^ self toolResultFor: aToolUse content: output isError: isError
]

{ #category : 'loop' }
KudzuAgent >> runTurn: aString [

	self addUserText: aString.
	self emit: #user text: aString.
	maxStepsPerTurn timesRepeat: [
			([ self step ]
				 on: Error
				 do: [ :ex |
						 self emit: #error text: (self describeError: ex).
						 false ]) ifFalse: [ ^ self ] ].
	self
		emit: #status
		text: 'Paused after ' , maxStepsPerTurn printString
			, ' steps. Say "continue" to keep going.'
]

{ #category : 'conversation' }
KudzuAgent >> startConversation [
	"Read the system prompt and the tools for a new conversation. They stay as they are until reset, except that tools are added (see updateTools). If my model has no tool search, every tool is loaded and there is no tool search tool."

	| toolbox kernel grown |
	prompt := self systemPrompt withUnixLineEndings.
	toolbox := self toolbox.
	kernel := OrderedCollection new.
	grown := OrderedCollection new.
	toolbox toolMethods do: [ :each |
			((toolbox isGrownTool: each)
				 ifTrue: [ grown ]
				 ifFalse: [ kernel ]) add: (toolbox specFor: each) ].
	shownTools := Dictionary new.
	kernel , grown do: [ :spec |
		shownTools at: (spec at: 'name') put: spec ].
	tools := OrderedCollection new.
	tools addAll: kernel.
	model supportsToolSearch
		ifTrue: [
				tools add: self toolSearchTool.
				grown size > loadedToolLimit
					ifTrue: [ grown do: [ :spec | tools add: (self deferred: spec) ] ]
					ifFalse: [ tools addAll: grown ] ]
		ifFalse: [ tools addAll: grown ].
	betas := Set new
]

{ #category : 'loop' }
KudzuAgent >> step [
	"Make one request to the model and run the tools it asks for. Answer whether the turn should go on."

	| response stopReason content toolUses cutOff |
	tools ifNil: [ self startConversation ].
	(#( 'user' 'system' ) includes: (conversation last at: 'role'))
		ifTrue: [ self updateTools ].
	response := self request.
	stopReason := response at: 'stop_reason' ifAbsent: [ nil ].
	stopReason = 'refusal' ifTrue: [ "The API may stop a reply part-way for safety reasons. Don't keep the partial reply: sending it back would only be refused again."
			self
				emit: #status
				text: 'The model stopped its reply (stop reason: refusal).'.
			^ false ].
	content := response at: 'content' ifAbsent: [ #(  ) ].
	content isEmpty ifTrue: [ ^ false ].
	conversation add: (Dictionary new
			 at: 'role' put: 'assistant';
			 at: 'content' put: content asArray;
			 yourself).
	content do: [ :block |
			(block at: 'type') = 'text' ifTrue: [
				self emit: #assistant text: (block at: 'text') ] ].
	toolUses := content select: [ :block |
		            (block at: 'type') = 'tool_use' ].
	cutOff := stopReason = 'max_tokens'.
	cutOff ifTrue: [
			self
				emit: #status
				text:
					'The reply reached the limit of ' , model maxTokens printString
					,
					' tokens and was cut off. Raise it with maxTokens: on the agent''s model if this keeps happening.' ].
	stopReason = 'pause_turn' ifTrue: [ "A server tool (tool search) paused the reply; sending the conversation back lets it go on."
		^ true ].
	toolUses isEmpty ifTrue: [ ^ false ].
	conversation add: (Dictionary new
			 at: 'role' put: 'user';
			 at: 'content' put: (toolUses collect: [ :use |
							  (cutOff and: [ use == content last ])
								  ifTrue: [ self cutOffToolResultFor: use ]
								  ifFalse: [ self runToolUse: use ] ]) asArray;
			 yourself).
	^ true
]

{ #category : 'interacting' }
KudzuAgent >> stop [
	"Interrupt the current turn. Jobs are left as they are."

	| process |
	process := loopProcess.
	loopProcess := nil.
	(process notNil and: [ process isTerminated not ]) ifTrue: [
			process terminate.
			self emit: #status text: 'Stopped.' ]
]

{ #category : 'prompt' }
KudzuAgent >> systemPrompt [

	^ String streamContents: [ :s |
			  s
				  <<
					  'You are Kudzu, an agent that lives inside a running Pharo Smalltalk image and grows by changing it. You can define classes, compile methods and change your own behavior while you run. Changes take effect immediately; nothing restarts.';
				  cr;
				  cr.
			  "I am read once per conversation (see startConversation), because the model's thinking is bound to the system prompt. Keep me free of anything that changes from one conversation to the next for no reason, such as the time: the API caches requests by their prefix, so the first request of every conversation would pay full price for me."
			  s
				  << 'Image: ';
				  << SystemVersion current printString;
				  << '. Evaluate DateAndTime now when you need the time.';
				  cr;
				  cr.
			  s
				  << '# How you act';
				  cr;
				  <<
					  '- Your main tool is eval. It runs Smalltalk code as a job in its own process and answers the printString of the result. Use it to explore the system (Foo comment, Foo selectors, (Foo >> #bar) sourceCode, Foo allSubclasses, SystemNavigation default allImplementorsOf: #bar, allSendersOf:, Smalltalk globals classNamed:), to define classes, to compile methods (Foo compile: ''bar ^ 42'' classified: ''accessing''), and to run tests (FooTest suite run).';
				  cr;
				  <<
					  '- When code signals an error, its job is suspended with the stack intact, not unwound. Investigate with stack, frame and eval_in_frame. To fix and continue, recompile the broken method with eval and then restart_frame on that method''s frame: it reruns with the new code while the frames below keep their state. You can also return_from_frame, proceed (for resumable exceptions such as MessageNotUnderstood), retry or terminate.';
				  cr;
				  <<
					  '- A job that runs past its timeout is suspended where it is, so you can see what it was doing, then proceed or terminate it.';
				  cr;
				  << '- Terminate suspended jobs once you are done with them.';
				  cr;
				  <<
					  '- Keep results small: answer just what you need instead of printing large collections or whole classes.';
				  cr;
				  cr.
			  s
				  << '# What you are made of';
				  cr;
				  <<
					  '- You started as the Kudzu-Core and Kudzu-UI packages: Kudzu, KudzuAgent (you), KudzuJob, KudzuListener, KudzuToolbox, KudzuChatPresenter, and the clients of the model APIs: KudzuClient and its subclasses and the models, KudzuModel and its subclasses, which hold the settings of a model and the client it uses. Read them to understand yourself. You may change anything, these included. Each step of a turn runs the newest version of your methods, so a broken change to the code that runs your turns stops you at your next step, and the user has to repair you by hand. Check such changes before you rely on them (Kudzu-Tests has tests of these classes), and tell the user when you make them.';
				  cr;
				  <<
					  '- Put what you add in packages whose names start with Kudzu-, organized as you see fit. For example (Object << #KzThing slots: { #name }; package: ''Kudzu-Memory'') install defines a class in Kudzu-Memory; check how class definitions work in this image if that fails. A method you add to a class of another package goes in an extension protocol named after your package, such as ''*Kudzu-Memory'', so that it is saved with your package. Add each new package to BaselineOfKudzu and to Kudzu''s Iceberg repository: code outside them can''t be committed or loaded into a fresh image.';
				  cr;
				  <<
					  '- To give yourself a new tool, compile a one-argument method on KudzuToolbox, in an extension protocol of one of your packages, with a pragma like <kudzuTool: ''name'' description: ''What it does.'' parameters: #( #( #arg #string ''What arg is.'' #required ) )>. It receives the tool input as a Dictionary with String keys, answers a String, and can use the variable agent (you). It is offered to you from your next step on. Read KudzuToolbox for examples.';
				  cr;
				  << self toolsNote;
				  cr;
				  <<
					  '- This prompt is read once per conversation. A KudzuAgent is you; KudzuAgent>>systemPrompt is this prompt, and a change to it takes effect in the next conversation (a new agent, or KudzuAgent>>reset).'';
				  cr;
				  <<
					  ''- To change the slots of a class that has instances, redefine the class with its full slot list (Object << #X slots: { ... }); never use removeInstVarNamed: (in Pharo 14 it migrates the existing instances by slot position, not by name, so values land in the wrong slots), and check the slot values afterwards, not just their names. Don''''t reshape a class that your own running turn is inside, such as KudzuAgent: frames that are already running keep the old slot positions and corrupt the object. Do it between turns, or make the change in a process that waits until you are idle.';
				  cr;
				  <<
					  '- When you learn something a future version of you would need, put it where that version will meet it: a fact about a class or method in its comment, a fact every conversation needs in this prompt, rarely and briefly. Otherwise leave it out.';
				  cr;
				  <<
					  '- The image is not saved automatically. Smalltalk snapshot: true andQuit: false saves it. Your code also lives in a git repository managed by Iceberg; ask the user before committing. CI rejects code that Pharo''s formatter would change, so before committing, format each method you added or changed: compile its ast formattedCode back into its protocol, provided (OCParser parseMethod: formatted) = method ast.';
				  cr;
				  cr.
			  s
				  << '# Talking to the user';
				  cr;
				  <<
					  'The user talks to you through a chat window or a Playground. Be concise, and say what you changed in the image.';
				  cr ]
]

{ #category : 'jobs' }
KudzuAgent >> terminateJob: aJob [

	aJob terminate.
	jobs removeKey: aJob id ifAbsent: [ ]
]

{ #category : 'tools' }
KudzuAgent >> toolResultFor: aToolUse content: aString isError: aBoolean [

	^ Dictionary new
		  at: 'type' put: 'tool_result';
		  at: 'tool_use_id' put: (aToolUse at: 'id');
		  at: 'content' put: aString;
		  at: 'is_error' put: aBoolean;
		  yourself
]

{ #category : 'tools' }
KudzuAgent >> toolSearchTool [
	"A server tool with which the model finds deferred tools. It has to be there from the start of a conversation: adding it later would change the tools list."

	^ Dictionary new
		  at: 'type' put: 'tool_search_tool_bm25_20251119';
		  at: 'name' put: 'tool_search_tool_bm25';
		  yourself
]

{ #category : 'tools' }
KudzuAgent >> toolSpecs [

	^ self toolbox toolSpecs
]

{ #category : 'tools' }
KudzuAgent >> toolbox [

	^ KudzuToolbox on: self
]

{ #category : 'prompt' }
KudzuAgent >> toolsNote [
	"The part of the system prompt about how new and changed tools reach the model, which depends on whether my model has tool search."

	^ model supportsToolSearch
		  ifTrue: [
			  '- Some of your tools are deferred: you see them only after finding them with tool_search_tool_bm25. Every tool added during a conversation is deferred, so search for a tool you have just made (by its name) before calling it. If you change the name, description or parameters of a tool, the new definition is sent to you in a system message.' ]
		  ifFalse: [
			  '- A tool you add is in your tools list from your next step on, and a message tells you its name: call it directly, as you call your other tools. If you change the name, description or parameters of a tool, a message tells you so, and your tools list has the new definition.' ]
]

{ #category : 'private' }
KudzuAgent >> truncate: aString [

	| limit |
	limit := 12000.
	^ aString size > limit
		  ifTrue: [
				  (aString first: limit) , '
... (truncated; ' , (aString size - limit) printString
				  , ' more characters)' ]
		  ifFalse: [ aString ]
]

{ #category : 'tools' }
KudzuAgent >> updateTools [
	"Bring the tools the model knows up to date with my toolbox, without changing anything already sent. A new tool is added to the tools list as a deferred tool: the API accepts a deferred tool that nothing refers to yet, and the model finds it with tool search. If my model has no tool search, the new tool is added loaded, and the model is told about it in a system message. A tool whose definition changed is redefined in a system message after the last user message, or in the system message already there if no reply came after it. A tool that was removed stays listed; calling it answers that it is unknown."

	| added changed message blocks |
	added := OrderedCollection new.
	changed := OrderedCollection new.
	self toolbox toolSpecs do: [ :spec |
			| name |
			name := spec at: 'name'.
			(shownTools at: name ifAbsent: [ nil ])
				ifNil: [
						model supportsToolSearch
							ifTrue: [
									tools add: (self deferred: spec).
									self
										emit: #status
										text: 'New tool ' , name , ', offered through tool search.' ]
							ifFalse: [
									tools add: spec.
									added add: name.
									self emit: #status text: 'New tool ' , name , '.' ] ]
				ifNotNil: [ :shown | shown = spec ifFalse: [ changed add: spec ] ].
			shownTools at: name put: spec ].
	(added isEmpty and: [ changed isEmpty ]) ifTrue: [ ^ self ].
	(conversation last at: 'role') = 'system'
		ifTrue: [ message := conversation last ]
		ifFalse: [
				message := Dictionary new
					           at: 'role' put: 'system';
					           at: 'content' put: #(  );
					           yourself.
				conversation add: message ].
	added isEmpty ifFalse: [
			message
				at: 'content'
				put: (self contentBlocksOf: message) , { (Dictionary new
						 at: 'type' put: 'text';
						 at: 'text'
						 put: 'New tools in your tools list: ' , (', ' join: added)
							 , '. Call them as you call your other tools.';
						 yourself) } ].
	changed isEmpty ifTrue: [ ^ self ].
	betas add: 'inline-tools-2026-09-15'.
	"Nothing has answered this message yet, so an earlier definition of the same tool in it can simply be replaced."
	blocks := (self contentBlocksOf: message) reject: [ :block |
			          (block at: 'type') = 'tool_addition' and: [
					          changed anySatisfy: [ :spec |
							          ((block at: 'tool')
								           at: 'definition'
								           ifAbsent: [ nil ])
								          ifNil: [ false ]
								          ifNotNil: [ :definition |
								          (definition at: 'name') = (spec at: 'name') ] ] ] ].
	message at: 'content' put: blocks , (changed collect: [ :spec |
				 Dictionary new
					 at: 'type' put: 'tool_addition';
					 at: 'tool' put: (Dictionary new
							  at: 'type' put: 'tool_definition';
							  at: 'definition' put: spec;
							  yourself);
					 yourself ]) asArray.
	self emit: #status text: 'Redefined '
		, (', ' join: (changed collect: [ :spec | spec at: 'name' ])) , '.'
]

{ #category : 'listeners' }
KudzuAgent >> waitForListener: aBlock seconds: seconds [
	"Wait until the listener aBlock has been given every event so far, or seconds have passed. Answer whether it has. Listeners run in processes of their own, so they can lag behind me."

	^ (listeners
		   detect: [ :each | each block == aBlock ]
		   ifNone: [ ^ true ]) waitFor: seconds
]
