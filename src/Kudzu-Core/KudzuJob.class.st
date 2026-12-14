"
I am a piece of Smalltalk code running in my own process on behalf of the agent.

When my code signals an error, I don't unwind the stack. I park my process inside the exception handler, on top of the signaling frames, so the agent can inspect the live stack, fix code, and then restart a frame, return from one, proceed, retry, or terminate me. When I run longer than my timeout, I suspend my process wherever it is, so runaway loops can be inspected too.

My process runs at a lower priority than the agent, so the agent can always interrupt me.

States:
	#running     my process is running
	#finished    my code answered a value (see #result)
	#failed      my code did not compile (see #result)
	#suspended   parked on an exception (see #exception); the stack is live
	#timedOut    suspended where it was when time ran out; the stack is live
	#terminated  my process was terminated
"
Class {
	#name : 'KudzuJob',
	#superclass : 'Object',
	#instVars : [
		'id',
		'source',
		'block',
		'process',
		'state',
		'result',
		'exception',
		'bottom',
		'pendingAction',
		'startTime',
		'endTime'
	],
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'instance creation' }
KudzuJob class >> id: anInteger source: aString block: aBlock [

	^ self new setId: anInteger source: aString block: aBlock
]

{ #category : 'private' }
KudzuJob >> continue [

	state := #running.
	process resume
]

{ #category : 'printing' }
KudzuJob >> describeException [

	^ [ exception description ]
		  on: Error
		  do: [ :ex | exception class name ]
]

{ #category : 'printing' }
KudzuJob >> describeFrame: aContext [

	^ [ aContext printString ]
		  on: Error
		  do: [ :ex | '<frame: ' , ex description , '>' ]
]

{ #category : 'accessing' }
KudzuJob >> elapsedMilliseconds [

	startTime ifNil: [ ^ 0 ].
	^ (endTime ifNil: [ Time millisecondClockValue ]) - startTime
]

{ #category : 'private' }
KudzuJob >> ensureParked [

	self isParked ifFalse: [
			KudzuError signal:
				'Job ' , id printString , ' is not suspended (it is ' , state
				, ').' ]
]

{ #category : 'debugging' }
KudzuJob >> evaluationBlockFor: aString inFrameAt: anInteger [
	"Answer a block that evaluates aString in the context of one of my frames, with access to its receiver, arguments and temporaries. The agent runs it as a job of its own."

	| context |
	self ensureParked.
	context := self frameAt: anInteger.
	^ [
		  Smalltalk compiler
			  source: aString;
			  context: context;
			  receiver: context receiver;
			  evaluate ]
]

{ #category : 'accessing' }
KudzuJob >> exception [

	^ exception
]

{ #category : 'private' }
KudzuJob >> exception: anException isKindOfAnyNamed: names [
	"Compare by name, so that I don't depend on classes that move between Pharo versions."

	^ anException class withAllSuperclasses anySatisfy: [ :each |
		  names includes: each name ]
]

{ #category : 'debugging' }
KudzuJob >> frameAt: anInteger [

	| frames |
	frames := self frames.
	(anInteger between: 1 and: frames size) ifFalse: [
			KudzuError signal:
				'No frame ' , anInteger printString , '; job ' , id printString
				, ' has ' , frames size printString , ' frames.' ].
	^ frames at: anInteger
]

{ #category : 'debugging' }
KudzuJob >> frameDescriptionAt: anInteger [

	| context |
	self ensureParked.
	context := self frameAt: anInteger.
	^ String streamContents: [ :stream |
			  stream
				  << 'Frame ';
				  << anInteger printString;
				  << ': ';
				  << (self describeFrame: context);
				  cr.
			  stream
				  << 'Receiver: ';
				  << (self safePrint: context receiver limit: 300);
				  cr.
			  self printInstanceVariablesOf: context receiver on: stream.
			  self printTemporariesOf: context on: stream.
			  stream
				  cr;
				  << 'Source (the current expression is marked »like this«):';
				  cr;
				  << (self markedSourceOf: context) ]
]

{ #category : 'debugging' }
KudzuJob >> frames [
	"Answer my live frames, top first. For a job parked on an exception, the top is the frame that signaled it, so the exception machinery and my handler are hidden. The bottom is the frame of the evaluated code itself, so Kudzu's machinery below it is hidden too."

	| context frames |
	(process isNil or: [ process isTerminated ]) ifTrue: [ ^ #(  ) ].
	context := state == #suspended
		           ifTrue: [ exception signalerContext ]
		           ifFalse: [ process suspendedContext ].
	frames := OrderedCollection new.
	[ context isNil or: [ context == bottom ] ] whileFalse: [
			frames add: context.
			(context isBlockContext not and: [
				 #( #DoIt #DoItIn: ) includes: context selector ]) ifTrue: [
				^ frames ].
			context := context sender ].
	^ frames
]

{ #category : 'private' }
KudzuJob >> handle: anException [
	"I run in my own process, on top of the stack that signaled anException. Instead of unwinding, park here so that the agent can debug the live stack."

	| action |
	(self isIgnorable: anException) ifTrue: [ ^ anException resume ].
	(self isCompileError: anException) ifTrue: [
			result := anException.
			self settle: #failed.
			^ nil ].
	exception := anException.
	state := #suspended.
	Processor activeProcess suspend.
	"Someone resumed us. Either they left an action to perform on the exception (proceed, retry), or they rearranged the stack below us, in which case we never get here."
	action := pendingAction.
	pendingAction := nil.
	^ action ifNotNil: [ action value: anException ]
]

{ #category : 'accessing' }
KudzuJob >> id [

	^ id
]

{ #category : 'private' }
KudzuJob >> isCompileError: anException [

	^ self
		  exception: anException
		  isKindOfAnyNamed:
			  #( #CodeError #OCCodeError #SyntaxErrorNotification
			     #OCSemanticWarning )
]

{ #category : 'private' }
KudzuJob >> isIgnorable: anException [

	^ self exception: anException isKindOfAnyNamed: #( #Deprecation )
]

{ #category : 'testing' }
KudzuJob >> isParked [
	"Answer whether my process is suspended in a state that the debugging operations can work on."

	^ (#( #suspended #timedOut ) includes: state) and: [
		  process isSuspended ]
]

{ #category : 'testing' }
KudzuJob >> isSettled [

	process isTerminated ifTrue: [
			state == #running ifTrue: [ self settle: #terminated ].
			^ true ].
	state == #running ifTrue: [ ^ false ].
	state == #suspended ifTrue: [ ^ process isSuspended ].
	^ true
]

{ #category : 'printing' }
KudzuJob >> markedSourceOf: aContext [

	| source node marked |
	source := [ aContext method method sourceCode ]
		          on: Error
		          do: [ :ex |
				          [ aContext method sourceCode ]
					          on: Error
					          do: [ :ex2 | ^ '(source unavailable)' ] ].
	node := [ aContext sourceNodeExecuted ]
		        on: Error
		        do: [ :ex | nil ].
	marked := (node notNil and: [
			           (node start between: 1 and: source size) and: [
				           node stop between: node start and: source size ] ])
		          ifTrue: [
				          (source copyFrom: 1 to: node start - 1) , '»'
				          , (source copyFrom: node start to: node stop) , '«'
				          , (source copyFrom: node stop + 1 to: source size) ]
		          ifFalse: [ source ].
	^ marked size > 4000
		  ifTrue: [ (marked first: 4000) , '...' ]
		  ifFalse: [ marked ]
]

{ #category : 'private' }
KudzuJob >> popTo: aContext [

	| reached |
	reached := process popTo: aContext.
	reached == aContext ifFalse: [
			state := #timedOut.
			KudzuError signal:
				'An unwind block signaled an error while unwinding the stack. The job is now suspended at that error; look at its stack.' ]
]

{ #category : 'printing' }
KudzuJob >> printInstanceVariablesOf: anObject on: aStream [

	| names |
	names := [ anObject class allInstVarNames ]
		         on: Error
		         do: [ :ex | #(  ) ].
	names isEmpty ifTrue: [ ^ self ].
	aStream
		<< 'Instance variables:';
		cr.
	(names first: (names size min: 30)) withIndexDo: [ :name :index |
			aStream
				<< '  ';
				<< name;
				<< ' = ';
				<< (self safePrint: (anObject instVarAt: index) limit: 200);
				cr ]
]

{ #category : 'printing' }
KudzuJob >> printOn: aStream [

	aStream
		<< 'KudzuJob(';
		<< id printString;
		<< ' ';
		<< state;
		<< ')'
]

{ #category : 'printing' }
KudzuJob >> printStackOn: aStream limit: anInteger [

	| frames |
	frames := self frames.
	frames isEmpty ifTrue: [
			aStream << '(no frames)'.
			^ self ].
	(frames first: (anInteger min: frames size)) withIndexDo: [
			:context
			:index |
			aStream
				<< index printString;
				<< '. ';
				<< (self describeFrame: context);
				cr ].
	frames size > anInteger ifTrue: [
			aStream
				<< '... ';
				<< (frames size - anInteger) printString;
				<< ' more frames (use the stack tool to see them)';
				cr ]
]

{ #category : 'printing' }
KudzuJob >> printTemporariesOf: aContext on: aStream [

	| names |
	names := [ aContext tempNames ]
		         on: Error
		         do: [ :ex | #(  ) ].
	names isEmpty ifTrue: [ ^ self ].
	aStream
		<< 'Temporaries and arguments:';
		cr.
	names do: [ :name |
			| value |
			value := [ self safePrint: (aContext tempNamed: name) limit: 200 ]
				         on: Error
				         do: [ :ex | '<unavailable>' ].
			aStream
				<< '  ';
				<< name;
				<< ' = ';
				<< value;
				cr ]
]

{ #category : 'debugging' }
KudzuJob >> proceed: anObject [
	"Continue. A job that timed out just keeps running. A job parked on a resumable exception resumes it, so that the expression that signaled it answers anObject."

	self ensureParked.
	state == #timedOut ifTrue: [ ^ self continue ].
	exception isResumable ifFalse: [
			KudzuError signal: exception class name
				,
				' is not resumable. Use restart_frame or return_from_frame instead.' ].
	pendingAction := [ :ex | ex resume: anObject ].
	self continue
]

{ #category : 'accessing' }
KudzuJob >> process [

	^ process
]

{ #category : 'debugging' }
KudzuJob >> restartFrameAt: anInteger [
	"Unwind to the frame at anInteger and run it again from its beginning, using the current version of its method. This is how to fix and continue: recompile the broken method, then restart its frame. Frames below it keep their state."

	| context method |
	self ensureParked.
	context := self frameAt: anInteger.
	self popTo: context.
	context isBlockContext ifTrue: [
			context privRefresh.
			^ self continue ].
	method := context methodClass
		          compiledMethodAt: context selector
		          ifAbsent: [ context method ].
	method isQuick
		ifTrue: [ "Quick methods (like ^ 42) never run in a frame of their own, so answer their value directly."
				process return: context value: (method
						 valueWithReceiver: context receiver
						 arguments: context arguments) ]
		ifFalse: [ process restartTopWith: method ].
	self continue
]

{ #category : 'accessing' }
KudzuJob >> result [

	^ result
]

{ #category : 'printing' }
KudzuJob >> resultString [

	^ self safePrint: result limit: 4000
]

{ #category : 'debugging' }
KudzuJob >> retry [
	"Run my code again from the beginning, for example after fixing a method it calls."

	self ensureParked.
	state == #suspended ifFalse: [
			KudzuError signal:
				'Only a job suspended on an exception can be retried. Terminate this one and start a new one instead.' ].
	pendingAction := [ :ex | ex retry ].
	self continue
]

{ #category : 'debugging' }
KudzuJob >> returnFromFrameAt: anInteger value: anObject [
	"Make the frame at anInteger return anObject to its caller, discarding the frames above it, and continue."

	| context |
	self ensureParked.
	context := self frameAt: anInteger.
	self popTo: context.
	process return: context value: anObject.
	self continue
]

{ #category : 'private' }
KudzuJob >> run [

	| value |
	value := [
		         bottom := thisContext.
		         block value ]
		         on: Error , Halt , Warning
		         do: [ :ex | self handle: ex ].
	state == #running ifTrue: [
			result := value.
			self settle: #finished ]
]

{ #category : 'printing' }
KudzuJob >> safePrint: anObject limit: anInteger [

	^ [ anObject printStringLimitedTo: anInteger ]
		  on: Error
		  do: [ :ex | '<printString failed: ' , ex description , '>' ]
]

{ #category : 'initialization' }
KudzuJob >> setId: anInteger source: aString block: aBlock [

	id := anInteger.
	source := aString.
	block := aBlock.
	state := #new
]

{ #category : 'private' }
KudzuJob >> settle: aSymbol [

	state := aSymbol.
	endTime := Time millisecondClockValue
]

{ #category : 'accessing' }
KudzuJob >> source [

	^ source
]

{ #category : 'printing' }
KudzuJob >> sourcePreview [

	| line |
	line := source lines
		        ifEmpty: [ '' ]
		        ifNotEmpty: [ :lines | lines first ].
	^ line size > 80
		  ifTrue: [ (line first: 80) , '...' ]
		  ifFalse: [ line ]
]

{ #category : 'debugging' }
KudzuJob >> stackDescriptionLimit: anInteger [

	self ensureParked.
	^ String streamContents: [ :stream |
		  self printStackOn: stream limit: anInteger ]
]

{ #category : 'running' }
KudzuJob >> start [

	state := #running.
	startTime := Time millisecondClockValue.
	process := [ self run ] newProcess.
	process
		priority: Processor userBackgroundPriority;
		name: 'kudzu job ' , id printString.
	process resume
]

{ #category : 'accessing' }
KudzuJob >> state [

	^ state
]

{ #category : 'printing' }
KudzuJob >> summary [

	^ String streamContents: [ :stream |
			  stream
				  << 'Job ';
				  << id printString;
				  << ' '.
			  state == #finished ifTrue: [
					  stream
						  << 'finished in ';
						  << self elapsedMilliseconds printString;
						  << ' ms. Result: ';
						  << self resultString ].
			  state == #failed ifTrue: [
					  stream
						  << 'did not compile: ';
						  << ([ result description ]
								   on: Error
								   do: [ :ex | result class name ]) ].
			  state == #terminated ifTrue: [ stream << 'was terminated.' ].
			  state == #running ifTrue: [ stream << 'is still running.' ].
			  state == #suspended ifTrue: [
					  stream
						  << 'is suspended on ';
						  << self describeException;
						  << '. Its stack is live:';
						  cr;
						  cr.
					  self printStackOn: stream limit: 12 ].
			  state == #timedOut ifTrue: [
					  stream
						  <<
							  'ran out of time and is suspended where it was. Its stack is live:';
						  cr;
						  cr.
					  self printStackOn: stream limit: 12 ] ]
]

{ #category : 'running' }
KudzuJob >> terminate [

	(process notNil and: [ process isTerminated not ]) ifTrue: [
		process terminate ].
	self settle: #terminated
]

{ #category : 'private' }
KudzuJob >> timeOut [

	state == #running ifTrue: [
			process suspend.
			state := #timedOut.
			^ self ].
	"We raced with the job parking itself on an exception. Give it a moment to finish doing so."
	[ self isSettled ] whileFalse: [ (Delay forMilliseconds: 5) wait ]
]

{ #category : 'running' }
KudzuJob >> waitFor: seconds [
	"Wait until I finish, fail, park on an exception, or run out of time. Answer self."

	| deadline |
	deadline := Time millisecondClockValue + (seconds * 1000) rounded.
	[ self isSettled ] whileFalse: [
			Time millisecondClockValue >= deadline ifTrue: [
					self timeOut.
					^ self ].
			(Delay forMilliseconds: 10) wait ]
]
