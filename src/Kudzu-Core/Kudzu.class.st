"
I am the front door to Kudzu.

	Kudzu open.            ""chat window""
	Kudzu ask: 'Hello'.    ""ask from a Playground; output goes to the Transcript""
	Kudzu stop.            ""interrupt the current turn""
	Kudzu reset.           ""forget the conversation and terminate all jobs""
	Kudzu agent.           ""the agent itself""
"
Class {
	#name : 'Kudzu',
	#superclass : 'Object',
	#classVars : [
		'Agent'
	],
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'accessing' }
Kudzu class >> agent [

	^ Agent ifNil: [ Agent := KudzuAgent new ]
]

{ #category : 'accessing' }
Kudzu class >> agent: aKudzuAgent [

	Agent := aKudzuAgent
]

{ #category : 'interacting' }
Kudzu class >> ask: aString [

	self agent ask: aString
]

{ #category : 'interacting' }
Kudzu class >> open [

	^ (Smalltalk at: #KudzuChatPresenter) openOn: self agent
]

{ #category : 'interacting' }
Kudzu class >> reset [

	self agent reset
]

{ #category : 'interacting' }
Kudzu class >> stop [

	self agent stop
]
