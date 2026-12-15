"
I hold the tools the agent can call. Every method of mine with a <kudzuTool:description:parameters:> pragma is a tool, so a new tool is just a new method, and it is offered to the model from the agent's next step on.

	eval: input [
		<kudzuTool: 'eval'
		 description: 'What the tool does.'
		 parameters: #( #( #code #string 'What this parameter is.' #required ) )>
		...
	]

Each parameter is #( name type description #required/#optional ), where type is a JSON Schema type (string, integer, number, boolean, object, array). The method receives the tool input as a Dictionary with String keys and answers a String. Inside it, the agent is available as `agent`.

Tools that the agent grows for itself go in an extension protocol of one of its own packages (such as '*Kudzu-Memory'), so that they are saved with that package. Such grown tools may be deferred: the model sees them only after finding them with tool search (see KudzuAgent>>startConversation).
"
Class {
	#name : 'KudzuToolbox',
	#superclass : 'Object',
	#instVars : [
		'agent'
	],
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'instance creation' }
KudzuToolbox class >> on: aKudzuAgent [

	^ self new setAgent: aKudzuAgent
]

{ #category : 'accessing' }
KudzuToolbox >> agent [

	^ agent
]

{ #category : 'tools' }
KudzuToolbox >> eval: input [

	<kudzuTool: 'eval' description:
	'Evaluate Smalltalk code in this image as a new job and answer the printString of its result. If the code signals an error, the job is suspended with its stack intact instead of unwinding: use stack, frame and eval_in_frame to investigate, then restart_frame, return_from_frame, proceed, retry or terminate. If it runs longer than its timeout, it is suspended where it is, so you can see what it was doing.'
	parameters:
		#( #( #code #string 'Smalltalk statements, as in a Playground. Temporaries are allowed (| a b |). The value of the last statement is the result.'
		      #required )
		   #( #timeout #number 'Seconds before the job is suspended. Default 30.'
		      #optional ) )>
	| code |
	code := input at: 'code'.
	^ (agent
		   runJob: [ Smalltalk compiler evaluate: code ]
		   source: code
		   timeout: (self timeoutFrom: input)) summary
]

{ #category : 'tools' }
KudzuToolbox >> evalInFrame: input [

	<kudzuTool: 'eval_in_frame' description:
	'Evaluate Smalltalk code in the context of a frame of a suspended job, with access to that frame''s receiver (self), arguments and temporaries. It runs as a new job, which can itself be debugged.'
	parameters: #( #( #job #integer 'Job id.' #required )
		   #( #frame #integer 'Frame number from the stack. Default 1.'
		      #optional )
		   #( #code #string 'Smalltalk statements to evaluate in that frame.'
		      #required )
		   #( #timeout #number 'Seconds before the new job is suspended. Default 30.'
		      #optional ) )>
	| code block |
	code := input at: 'code'.
	block := (self jobFrom: input)
		         evaluationBlockFor: code
		         inFrameAt: (self frameIndexFrom: input).
	^ (agent
		   runJob: block
		   source: code
		   timeout: (self timeoutFrom: input)) summary
]

{ #category : 'tools' }
KudzuToolbox >> frame: input [

	<kudzuTool: 'frame' description:
	'Show one frame of a suspended job: its receiver and instance variables, its temporaries and arguments, and its method source with the current expression marked.'
	parameters: #( #( #job #integer 'Job id.' #required )
		   #( #frame #integer 'Frame number from the stack. Default 1.'
		      #optional ) )>
	^ (self jobFrom: input) frameDescriptionAt:
		  (self frameIndexFrom: input)
]

{ #category : 'private' }
KudzuToolbox >> frameIndexFrom: input [

	^ (input at: 'frame' ifAbsent: [ 1 ]) asInteger
]

{ #category : 'specs' }
KudzuToolbox >> isGrownTool: aCompiledMethod [
	"Answer whether a tool method was added by a package other than mine, which is how the agent grows tools."

	^ aCompiledMethod package ~= self class package
]

{ #category : 'private' }
KudzuToolbox >> jobFrom: input [

	^ agent jobAt: (input at: 'job')
]

{ #category : 'tools' }
KudzuToolbox >> jobs: input [

	<kudzuTool: 'jobs' description:
	'List the current jobs and their states.' parameters: #(  )>
	^ agent jobsDescription
]

{ #category : 'tools' }
KudzuToolbox >> proceed: input [

	<kudzuTool: 'proceed' description:
	'Continue a suspended job. A job that timed out keeps running. A job suspended on a resumable exception (MessageNotUnderstood, Warning, Halt...) resumes it, so that the expression that signaled it answers the given value.'
	parameters: #( #( #job #integer 'Job id.' #required )
		   #( #value #string 'Smalltalk expression for the value to resume with. Default nil.'
		      #optional )
		   #( #timeout #number 'Seconds to wait before suspending the job again. Default 30.'
		      #optional ) )>
	| job |
	job := self jobFrom: input.
	job proceed: (self valueFrom: input).
	^ (job waitFor: (self timeoutFrom: input)) summary
]

{ #category : 'tools' }
KudzuToolbox >> restartFrame: input [

	<kudzuTool: 'restart_frame' description:
	'Unwind a suspended job to a frame, run that frame again from its beginning using the newest version of its method, and continue the job. This is how to fix and continue: recompile the broken method with eval, then restart its frame. The frames below it keep their state.'
	parameters: #( #( #job #integer 'Job id.' #required )
		   #( #frame #integer 'Frame number from the stack.'
		      #required ) #( #timeout #number 'Seconds to wait before suspending the job again. Default 30.'
		      #optional ) )>
	| job |
	job := self jobFrom: input.
	job restartFrameAt: (input at: 'frame') asInteger.
	^ (job waitFor: (self timeoutFrom: input)) summary
]

{ #category : 'tools' }
KudzuToolbox >> retry: input [

	<kudzuTool: 'retry' description:
	'Run the code of a job suspended on an exception again from the beginning, for example after fixing a method that it calls.'
	parameters: #( #( #job #integer 'Job id.' #required )
		   #( #timeout #number 'Seconds to wait before suspending the job again. Default 30.'
		      #optional ) )>
	| job |
	job := self jobFrom: input.
	job retry.
	^ (job waitFor: (self timeoutFrom: input)) summary
]

{ #category : 'tools' }
KudzuToolbox >> returnFromFrame: input [

	<kudzuTool: 'return_from_frame' description:
	'Make a frame of a suspended job return a value to its caller, discarding the frames above it, and continue the job.'
	parameters: #( #( #job #integer 'Job id.' #required )
		   #( #frame #integer 'Frame number from the stack.'
		      #required ) #( #value #string 'Smalltalk expression for the value to return. Default nil.'
		      #optional )
		   #( #timeout #number 'Seconds to wait before suspending the job again. Default 30.'
		      #optional ) )>
	| job |
	job := self jobFrom: input.
	job
		returnFromFrameAt: (input at: 'frame') asInteger
		value: (self valueFrom: input).
	^ (job waitFor: (self timeoutFrom: input)) summary
]

{ #category : 'running' }
KudzuToolbox >> run: aToolName with: input [

	| method |
	method := self toolMethods
		          detect: [ :each |
		          (self toolPragmaOf: each) arguments first = aToolName ]
		          ifNone: [ ^ 'Unknown tool: ' , aToolName ].
	^ self perform: method selector with: input
]

{ #category : 'initialization' }
KudzuToolbox >> setAgent: aKudzuAgent [

	agent := aKudzuAgent
]

{ #category : 'specs' }
KudzuToolbox >> specFor: aCompiledMethod [

	^ self specForPragma: (self toolPragmaOf: aCompiledMethod)
]

{ #category : 'specs' }
KudzuToolbox >> specForPragma: aPragma [
	"Answer the tool definition for the Messages API: name, description and a JSON Schema for the input."

	| properties required |
	properties := Dictionary new.
	required := OrderedCollection new.
	aPragma arguments third do: [ :parameter |
			properties at: parameter first asString put: (Dictionary new
					 at: 'type' put: parameter second asString;
					 at: 'description' put: parameter third;
					 yourself).
			(parameter size < 4 or: [ parameter fourth = #required ]) ifTrue: [
				required add: parameter first asString ] ].
	^ Dictionary new
		  at: 'name' put: aPragma arguments first;
		  at: 'description' put: aPragma arguments second;
		  at: 'input_schema' put: (Dictionary new
				   at: 'type' put: 'object';
				   at: 'properties' put: properties;
				   at: 'required' put: required asArray;
				   yourself);
		  yourself
]

{ #category : 'tools' }
KudzuToolbox >> stack: input [

	<kudzuTool: 'stack' description:
	'Show the live stack of a suspended job, top frame first. The frame numbers are what the other debugging tools take.'
	parameters: #( #( #job #integer 'Job id.' #required )
		   #( #count #integer 'How many frames to show. Default 30.'
		      #optional ) )>
	^ (self jobFrom: input) stackDescriptionLimit:
		  (input at: 'count' ifAbsent: [ 30 ]) asInteger
]

{ #category : 'tools' }
KudzuToolbox >> terminate: input [

	<kudzuTool: 'terminate' description:
	'Terminate a job and forget it. Terminate suspended jobs once you are done with them.'
	parameters: #( #( #job #integer 'Job id.' #required ) )>
	| job |
	job := self jobFrom: input.
	agent terminateJob: job.
	^ 'Job ' , job id printString , ' terminated.'
]

{ #category : 'private' }
KudzuToolbox >> timeoutFrom: input [

	^ (input at: 'timeout' ifAbsent: [ agent defaultTimeout ]) asNumber
]

{ #category : 'specs' }
KudzuToolbox >> toolMethods [

	^ (self class methods select: [ :each |
		   (self toolPragmaOf: each) notNil ]) asSortedCollection: [ :a :b |
		  a selector <= b selector ]
]

{ #category : 'specs' }
KudzuToolbox >> toolPragmaOf: aCompiledMethod [

	^ aCompiledMethod pragmas
		  detect: [ :each |
		  each selector = #kudzuTool:description:parameters: ]
		  ifNone: [ nil ]
]

{ #category : 'specs' }
KudzuToolbox >> toolSpecs [

	^ (self toolMethods collect: [ :each | self specFor: each ]) asArray
]

{ #category : 'private' }
KudzuToolbox >> valueFrom: input [

	| value |
	value := input at: 'value' ifAbsent: [ ^ nil ].
	^ value isString
		  ifTrue: [ Smalltalk compiler evaluate: value ]
		  ifFalse: [ value ]
]
