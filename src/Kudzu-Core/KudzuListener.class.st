"
I give the agent's events to one listener block, from a process of my own, so that a listener that blocks holds up only itself: not the agent, and not the other listeners.

That matters because a suspended job keeps the locks it holds. A job parked inside the Transcript's critical section, for example, would otherwise stop the agent at the next line it logs to the Transcript, in the middle of a turn.

The block gets the events in the order they were emitted. While it is blocked, events wait in my queue.
"
Class {
	#name : 'KudzuListener',
	#superclass : 'Object',
	#instVars : [
		'block',
		'queue',
		'process',
		'emitted',
		'delivered'
	],
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'instance creation' }
KudzuListener class >> on: aBlock [

	^ self new setBlock: aBlock
]

{ #category : 'accessing' }
KudzuListener >> block [

	^ block
]

{ #category : 'private' }
KudzuListener >> deliver: anEvent [

	[
		[ block value: anEvent key value: anEvent value ]
			on: Error
			do: [ :ex | "A broken listener must not stop the events after this one."
			 ] ] ensure: [ delivered := delivered + 1 ]
]

{ #category : 'emitting' }
KudzuListener >> emit: aKind text: aString [
	"Queue the event and answer at once, whatever the block is doing."

	emitted := emitted + 1.
	queue nextPut: aKind -> aString
]

{ #category : 'testing' }
KudzuListener >> isIdle [
	"Answer whether the block has been given every event so far."

	^ delivered >= emitted
]

{ #category : 'initialization' }
KudzuListener >> setBlock: aBlock [

	block := aBlock.
	queue := SharedQueue new.
	emitted := 0.
	delivered := 0.
	process := [ [ self deliver: queue next ] repeat ] newProcess.
	process
		priority: Processor userSchedulingPriority;
		name: 'kudzu listener'.
	process resume
]

{ #category : 'running' }
KudzuListener >> stop [

	process ifNotNil: [
			process terminate.
			process := nil ]
]

{ #category : 'waiting' }
KudzuListener >> waitFor: seconds [
	"Wait until the block has been given every event so far, or seconds have passed. Answer whether it has."

	| deadline |
	deadline := Time millisecondClockValue + (seconds * 1000) rounded.
	[ self isIdle ] whileFalse: [
			Time millisecondClockValue >= deadline ifTrue: [ ^ false ].
			(Delay forMilliseconds: 5) wait ].
	^ true
]
