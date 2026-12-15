"
A tool definition added to a system message, which redefines a tool in mid-conversation (see KudzuAgent>>updateTools). definition is the tool's spec.
"
Class {
	#name : 'KudzuToolAdditionBlock',
	#superclass : 'KudzuContentBlock',
	#instVars : [
		'definition'
	],
	#category : 'Kudzu-Conversation',
	#package : 'Kudzu-Conversation'
}

{ #category : 'instance creation' }
KudzuToolAdditionBlock class >> definition: aSpec [

	^ self new
		  definition: aSpec;
		  yourself
]

{ #category : 'wire format' }
KudzuToolAdditionBlock class >> wireFields [

	^ Dictionary new
		  at: 'tool' put: #tool;
		  yourself
]

{ #category : 'wire format' }
KudzuToolAdditionBlock class >> wireType [

	^ 'tool_addition'
]

{ #category : 'accessing' }
KudzuToolAdditionBlock >> definition [

	^ definition
]

{ #category : 'accessing' }
KudzuToolAdditionBlock >> definition: anObject [

	definition := anObject
]

{ #category : 'testing' }
KudzuToolAdditionBlock >> isToolAddition [

	^ true
]

{ #category : 'wire format' }
KudzuToolAdditionBlock >> tool [

	^ definition ifNotNil: [
			  Dictionary new
				  at: 'type' put: 'tool_definition';
				  at: 'definition' put: definition;
				  yourself ]
]

{ #category : 'wire format' }
KudzuToolAdditionBlock >> tool: aDictionary [

	definition := aDictionary at: 'definition' ifAbsent: [ nil ]
]
