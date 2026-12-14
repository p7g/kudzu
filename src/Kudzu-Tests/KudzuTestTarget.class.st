"
I give KudzuJobTest a method to break, fix and restart. The tests recompile #compute and put it back afterwards.
"
Class {
	#name : 'KudzuTestTarget',
	#superclass : 'Object',
	#category : 'Kudzu-Tests',
	#package : 'Kudzu-Tests'
}

{ #category : 'computing' }
KudzuTestTarget >> answer [

	^ self compute + 0
]

{ #category : 'computing' }
KudzuTestTarget >> compute [

	^ 1 / 0
]
