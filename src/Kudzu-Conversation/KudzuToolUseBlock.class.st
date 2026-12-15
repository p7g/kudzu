"
A call of a tool by the model: the id the result must refer to, the tool's name and its input (a Dictionary).
"
Class {
	#name : 'KudzuToolUseBlock',
	#superclass : 'KudzuContentBlock',
	#instVars : [
		'id',
		'name',
		'input'
	],
	#category : 'Kudzu-Conversation',
	#package : 'Kudzu-Conversation'
}

{ #category : 'instance creation' }
KudzuToolUseBlock class >> id: anId name: aString input: aDictionary [

	^ self new
		  id: anId;
		  name: aString;
		  input: aDictionary;
		  yourself
]

{ #category : 'wire format' }
KudzuToolUseBlock class >> wireFields [

	^ Dictionary new
		  at: 'id' put: #id;
		  at: 'name' put: #name;
		  at: 'input' put: #input;
		  yourself
]

{ #category : 'wire format' }
KudzuToolUseBlock class >> wireType [

	^ 'tool_use'
]

{ #category : 'accessing' }
KudzuToolUseBlock >> id [

	^ id
]

{ #category : 'accessing' }
KudzuToolUseBlock >> id: anObject [

	id := anObject
]

{ #category : 'accessing' }
KudzuToolUseBlock >> input [

	^ input
]

{ #category : 'accessing' }
KudzuToolUseBlock >> input: anObject [

	input := anObject
]

{ #category : 'accessing' }
KudzuToolUseBlock >> inputOrEmpty [
	"My input, a Dictionary even if the model sent something else."

	^ input isDictionary
		  ifTrue: [ input ]
		  ifFalse: [ Dictionary new ]
]

{ #category : 'testing' }
KudzuToolUseBlock >> isToolUse [

	^ true
]

{ #category : 'accessing' }
KudzuToolUseBlock >> name [

	^ name
]

{ #category : 'accessing' }
KudzuToolUseBlock >> name: anObject [

	name := anObject
]
