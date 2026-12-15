"
The answer to a KudzuToolUseBlock, in the message that follows the call. content is a String or a collection of blocks.
"
Class {
	#name : 'KudzuToolResultBlock',
	#superclass : 'KudzuContentBlock',
	#instVars : [
		'toolUseId',
		'content',
		'isError'
	],
	#category : 'Kudzu-Conversation',
	#package : 'Kudzu-Conversation'
}

{ #category : 'instance creation' }
KudzuToolResultBlock class >> toolUseId: anId content: aString isError: aBoolean [

	^ self new
		  toolUseId: anId;
		  content: aString;
		  isError: aBoolean;
		  yourself
]

{ #category : 'wire format' }
KudzuToolResultBlock class >> wireFields [

	^ Dictionary new
		  at: 'tool_use_id' put: #toolUseId;
		  at: 'content' put: #content;
		  at: 'is_error' put: #isError;
		  yourself
]

{ #category : 'wire format' }
KudzuToolResultBlock class >> wireType [

	^ 'tool_result'
]

{ #category : 'accessing' }
KudzuToolResultBlock >> content [

	^ content
]

{ #category : 'accessing' }
KudzuToolResultBlock >> content: aStringOrBlocks [

	content := aStringOrBlocks isString
		           ifTrue: [ aStringOrBlocks ]
		           ifFalse: [ aStringOrBlocks asArray collect: [ :each | KudzuContentBlock from: each ] ]
]

{ #category : 'accessing' }
KudzuToolResultBlock >> isError [

	^ isError == true
]

{ #category : 'accessing' }
KudzuToolResultBlock >> isError: aBoolean [

	isError := aBoolean
]

{ #category : 'testing' }
KudzuToolResultBlock >> isToolResult [

	^ true
]

{ #category : 'accessing' }
KudzuToolResultBlock >> toolUseId [

	^ toolUseId
]

{ #category : 'accessing' }
KudzuToolResultBlock >> toolUseId: anObject [

	toolUseId := anObject
]
