"
Any block that has no class of its own (thinking, a server tool use, an item of the Responses API...). The keys other than type are in extras, so it goes back to the API as it came.
"
Class {
	#name : 'KudzuRawBlock',
	#superclass : 'KudzuContentBlock',
	#instVars : [
		'type'
	],
	#category : 'Kudzu-Conversation',
	#package : 'Kudzu-Conversation'
}

{ #category : 'instance creation' }
KudzuRawBlock class >> type: aString [

	^ self new
		  type: aString;
		  yourself
]

{ #category : 'accessing' }
KudzuRawBlock >> type [

	^ type
]

{ #category : 'accessing' }
KudzuRawBlock >> type: anObject [

	type := anObject
]

{ #category : 'wire format' }
KudzuRawBlock >> wireAt: aKey put: aValue [

	aKey = 'type' ifTrue: [ ^ type := aValue ].
	^ super wireAt: aKey put: aValue
]
