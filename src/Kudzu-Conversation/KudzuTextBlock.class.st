"
Text from the user, the model or a system message.
"
Class {
	#name : 'KudzuTextBlock',
	#superclass : 'KudzuContentBlock',
	#instVars : [
		'text'
	],
	#category : 'Kudzu-Conversation',
	#package : 'Kudzu-Conversation'
}

{ #category : 'instance creation' }
KudzuTextBlock class >> text: aString [

	^ self new
		  text: aString;
		  yourself
]

{ #category : 'wire format' }
KudzuTextBlock class >> wireFields [

	^ Dictionary new
		  at: 'text' put: #text;
		  yourself
]

{ #category : 'wire format' }
KudzuTextBlock class >> wireType [

	^ 'text'
]

{ #category : 'testing' }
KudzuTextBlock >> isText [

	^ true
]

{ #category : 'accessing' }
KudzuTextBlock >> text [

	^ text
]

{ #category : 'accessing' }
KudzuTextBlock >> text: anObject [

	text := anObject
]
