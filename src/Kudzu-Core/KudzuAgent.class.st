"
I am Kudzu: an agent that lives in this image and grows by changing it.

A turn runs in its own process. Each step sends the conversation to the model, then runs the tools it asks for, until it answers without asking for any. Each step is a fresh message send, so changes to my methods take effect from the next step, even in the middle of a turn.

Code that I evaluate runs as a KudzuJob, which parks on errors instead of unwinding, so I can debug it. The tools are the methods of KudzuToolbox that carry a <kudzuTool:description:parameters:> pragma.

Listeners receive what happens during a turn as (kind, text) pairs, where kind is #user, #assistant, #tool, #result, #error or #status.
"
Class {
	#name : 'KudzuAgent',
	#superclass : 'Object',
	#instVars : [
		'client',
		'conversation',
		'jobs',
		'nextJobId',
		'listeners',
		'loopProcess',
		'notes',
		'maxStepsPerTurn',
		'defaultTimeout'
	],
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'listeners' }
KudzuAgent >> addListener: aBlock [
	"aBlock takes two arguments: the kind of event and its text."

	^ listeners add: aBlock
]

{ #category : 'conversation' }
KudzuAgent >> addUserText: aString [
	"Add the user's text to the conversation. If the previous turn was interrupted after the model asked for tools, answer those tool calls first, since the API requires it."

	| content last |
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
		 (conversation last at: 'role') = 'user' ]) ifTrue: [
			last := conversation last.
			last
				at: 'content'
				put: (self contentBlocksOf: last) , content asArray.
			^ self ].
	conversation add: (Dictionary new
			 at: 'role' put: 'user';
			 at: 'content' put: content asArray;
			 yourself)
]

{ #category : 'interacting' }
KudzuAgent >> ask: aString [
	"Start a turn in the background and answer immediately. Follow it through a listener (the Transcript by default) or the chat window."

	self isBusy ifTrue: [
			^ KudzuError signal:
				  'Kudzu is busy with another turn. Evaluate Kudzu stop to interrupt it.' ].
	loopProcess := [
	               [ self runTurn: aString ] ensure: [
		               loopProcess := nil ] ] newProcess.
	loopProcess
		priority: Processor userSchedulingPriority;
		name: 'kudzu agent'.
	loopProcess resume
]

{ #category : 'accessing' }
KudzuAgent >> client [

	^ client
]

{ #category : 'accessing' }
KudzuAgent >> client: aClient [

	client := aClient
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

{ #category : 'accessing' }
KudzuAgent >> defaultTimeout [
	"Seconds a job may run before it is suspended, unless a tool call says otherwise."

	^ defaultTimeout
]

{ #category : 'accessing' }
KudzuAgent >> defaultTimeout: seconds [

	defaultTimeout := seconds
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

	listeners copy do: [ :each |
			[ each value: aKind value: aString ]
				on: Error
				do: [ :ex | "A broken listener must not stop the agent." ] ]
]

{ #category : 'initialization' }
KudzuAgent >> initialize [

	super initialize.
	client := KudzuAnthropicClient new.
	conversation := OrderedCollection new.
	jobs := Dictionary new.
	nextJobId := 0.
	listeners := OrderedCollection new.
	notes := ''.
	maxStepsPerTurn := 50.
	defaultTimeout := 30.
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
KudzuAgent >> notes [
	"A short text that I keep for myself across conversations. It is part of my system prompt."

	^ notes
]

{ #category : 'accessing' }
KudzuAgent >> notes: aString [

	notes := aString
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

	listeners remove: aBlock ifAbsent: [ ]
]

{ #category : 'interacting' }
KudzuAgent >> reset [
	"Forget the conversation and terminate all jobs. Notes are kept."

	self stop.
	jobs do: [ :job | job terminate ].
	jobs := Dictionary new.
	conversation := OrderedCollection new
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
				 on: KudzuError , NetworkError
				 do: [ :ex |
						 self emit: #error text: ex description.
						 false ]) ifFalse: [ ^ self ] ].
	self
		emit: #status
		text: 'Paused after ' , maxStepsPerTurn printString
			, ' steps. Say "continue" to keep going.'
]

{ #category : 'loop' }
KudzuAgent >> step [
	"Make one request to the model and run the tools it asks for. Answer whether the turn should go on."

	| response content toolUses |
	response := client
		            complete: conversation asArray
		            system: self systemPrompt withUnixLineEndings
		            tools: self toolSpecs.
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
	toolUses isEmpty ifTrue: [ ^ false ].
	conversation add: (Dictionary new
			 at: 'role' put: 'user';
			 at: 'content'
			 put: (toolUses collect: [ :use | self runToolUse: use ]) asArray;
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
			  s
				  << 'Image: ';
				  << SystemVersion current printString;
				  << '. Now: ';
				  << DateAndTime now printString;
				  << '.';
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
					  '- Your kernel is the Kudzu-Core and Kudzu-UI packages: Kudzu, KudzuAgent (you), KudzuJob, KudzuToolbox, KudzuAnthropicClient, KudzuChatPresenter. Read them to understand yourself. Do not change them unless the user asks: if the kernel breaks, you stop working and the user has to repair you by hand.';
				  cr;
				  <<
					  '- Everything you add goes in the Kudzu-Growth package. Define classes in it, for example (Object << #KzThing slots: { #name }; package: ''Kudzu-Growth'') install, and check how class definitions work in this image if that fails. Methods you add to other classes, kernel classes included, go in the protocol ''*Kudzu-Growth''.';
				  cr;
				  <<
					  '- To give yourself a new tool, compile a one-argument method on KudzuToolbox in the protocol ''*Kudzu-Growth'', with a pragma like <kudzuTool: ''name'' description: ''What it does.'' parameters: #( #( #arg #string ''What arg is.'' #required ) )>. It receives the tool input as a Dictionary with String keys, answers a String, and can use the variable agent (you). It is offered to you from your next step on. Read KudzuToolbox for examples.';
				  cr;
				  <<
					  '- Kudzu agent is you. Kudzu agent notes is a short text included in this prompt; change it with Kudzu agent notes: ''...'' to remember things across conversations.';
				  cr;
				  <<
					  '- The image is not saved automatically. Smalltalk snapshot: true andQuit: false saves it. Your code also lives in a git repository managed by Iceberg; ask the user before committing.';
				  cr;
				  cr.
			  s
				  << '# Talking to the user';
				  cr;
				  <<
					  'The user talks to you through a chat window or a Playground. Be concise, and say what you changed in the image.';
				  cr.
			  notes isEmpty ifFalse: [
					  s
						  cr;
						  << '# Your notes';
						  cr;
						  << notes;
						  cr ] ]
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
KudzuAgent >> toolSpecs [

	^ self toolbox toolSpecs
]

{ #category : 'tools' }
KudzuAgent >> toolbox [

	^ KudzuToolbox on: self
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
