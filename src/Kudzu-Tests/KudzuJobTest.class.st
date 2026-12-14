"
I test the job machinery that the debugging tools are built on: parking on errors and timeouts, and continuing from a live stack.
"
Class {
	#name : 'KudzuJobTest',
	#superclass : 'TestCase',
	#instVars : [
		'jobs'
	],
	#category : 'Kudzu-Tests',
	#package : 'Kudzu-Tests'
}

{ #category : 'helpers' }
KudzuJobTest >> indexOf: aSelector in: aJob [

	^ aJob frames findFirst: [ :context |
		  context isBlockContext not and: [ context selector = aSelector ] ]
]

{ #category : 'helpers' }
KudzuJobTest >> restoreTarget [

	KudzuTestTarget
		compile: 'compute

	^ 1 / 0'
		classified: 'computing'
]

{ #category : 'helpers' }
KudzuJobTest >> runJob: aString [

	^ self runJob: aString timeout: 5
]

{ #category : 'helpers' }
KudzuJobTest >> runJob: aString timeout: seconds [

	^ self
		  startJob: [ Smalltalk compiler evaluate: aString ]
		  source: aString
		  timeout: seconds
]

{ #category : 'running' }
KudzuJobTest >> setUp [

	super setUp.
	jobs := OrderedCollection new
]

{ #category : 'helpers' }
KudzuJobTest >> startJob: aBlock source: aString timeout: seconds [

	| job |
	job := KudzuJob id: jobs size + 1 source: aString block: aBlock.
	jobs add: job.
	job start.
	^ job waitFor: seconds
]

{ #category : 'running' }
KudzuJobTest >> tearDown [

	jobs do: [ :job | job terminate ].
	self restoreTarget.
	super tearDown
]

{ #category : 'tests' }
KudzuJobTest >> testCompileErrorFails [

	| job |
	job := self runJob: '3 +'.
	self assert: job state equals: #failed
]

{ #category : 'tests' }
KudzuJobTest >> testErrorParksWithLiveStack [

	| job |
	job := self runJob: '1 / 0'.
	self assert: job state equals: #suspended.
	self assert: (job exception isKindOf: ZeroDivide).
	self assert: job process isSuspended.
	self assert: (self indexOf: #DoIt in: job) > 0.
	self assert: (job summary includesSubstring: 'ZeroDivide')
]

{ #category : 'tests' }
KudzuJobTest >> testEvalInFrameSeesTemporaries [

	| job block inner |
	job := self runJob: '| x | x := 41. x / 0'.
	block := job
		         evaluationBlockFor: 'x + 1'
		         inFrameAt: (self indexOf: #DoIt in: job).
	inner := self startJob: block source: 'x + 1' timeout: 5.
	self assert: inner state equals: #finished.
	self assert: inner result equals: 42
]

{ #category : 'tests' }
KudzuJobTest >> testFinishedJob [

	| job |
	job := self runJob: '3 + 4'.
	self assert: job state equals: #finished.
	self assert: job result equals: 7
]

{ #category : 'tests' }
KudzuJobTest >> testFrameDescription [

	| job description |
	job := self runJob: 'KudzuTestTarget new answer'.
	description := job frameDescriptionAt:
		               (self indexOf: #compute in: job).
	self assert: (description includesSubstring: 'compute').
	self assert: (description includesSubstring: 'KudzuTestTarget')
]

{ #category : 'tests' }
KudzuJobTest >> testProceedRefusesNonResumable [

	| job |
	job := self runJob: 'self error: ''boom'''.
	self should: [ job proceed: nil ] raise: KudzuError.
	self assert: job state equals: #suspended
]

{ #category : 'tests' }
KudzuJobTest >> testProceedResumesWithValue [

	| job |
	job := self runJob: 'nil kudzuNoSuchMessage'.
	self assert: job state equals: #suspended.
	job proceed: 42.
	job waitFor: 5.
	self assert: job state equals: #finished.
	self assert: job result equals: 42
]

{ #category : 'tests' }
KudzuJobTest >> testRestartFrameUsesNewCode [

	| job |
	job := self runJob: 'KudzuTestTarget new answer'.
	self assert: job state equals: #suspended.
	KudzuTestTarget
		compile: 'compute

	^ 6 * 7'
		classified: 'computing'.
	job restartFrameAt: (self indexOf: #compute in: job).
	job waitFor: 5.
	self assert: job state equals: #finished.
	self assert: job result equals: 42
]

{ #category : 'tests' }
KudzuJobTest >> testRestartFrameWithQuickMethod [

	| job |
	job := self runJob: 'KudzuTestTarget new answer'.
	KudzuTestTarget
		compile: 'compute

	^ 42'
		classified: 'computing'.
	job restartFrameAt: (self indexOf: #compute in: job).
	job waitFor: 5.
	self assert: job state equals: #finished.
	self assert: job result equals: 42
]

{ #category : 'tests' }
KudzuJobTest >> testRetryRunsAgain [

	| job |
	job := self runJob: 'KudzuTestTarget new answer'.
	KudzuTestTarget
		compile: 'compute

	^ 6 * 7'
		classified: 'computing'.
	job retry.
	job waitFor: 5.
	self assert: job state equals: #finished.
	self assert: job result equals: 42
]

{ #category : 'tests' }
KudzuJobTest >> testReturnFromFrame [

	| job index |
	job := self runJob: '1 / 0'.
	index := self indexOf: #/ in: job.
	self assert: index > 0.
	job returnFromFrameAt: index value: 42.
	job waitFor: 5.
	self assert: job state equals: #finished.
	self assert: job result equals: 42
]

{ #category : 'tests' }
KudzuJobTest >> testTerminate [

	| job |
	job := self runJob: '1 / 0'.
	job terminate.
	self assert: job state equals: #terminated.
	self assert: job process isTerminated
]

{ #category : 'tests' }
KudzuJobTest >> testTimeoutParksJob [

	| job |
	job := self runJob: '[ true ] whileTrue' timeout: 0.2.
	self assert: job state equals: #timedOut.
	self assert: job process isSuspended.
	self assert: job frames notEmpty
]
