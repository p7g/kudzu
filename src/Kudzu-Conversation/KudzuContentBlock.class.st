"
A block of content in a KudzuMessage: text, a tool call, a tool result, a tool definition added mid-conversation, or (KudzuRawBlock) any other block of the Messages API, kept as the API sent it. asDictionary answers the wire form; KudzuContentBlock class>>fromDictionary: reads it, and wireAt:put: fills a block key by key. Keys no accessor knows about are kept in extras (cache_control, the arguments of the Responses API), so a block read from the API goes back to it unchanged. KudzuContentBlock class>>wireFormOf: turns blocks and messages, wherever they are in a structure, into Dictionaries and Arrays for JSON.
"
Class {
	#name : 'KudzuContentBlock',
	#superclass : 'Object',
	#instVars : [
		'extras'
	],
	#category : 'Kudzu-Conversation',
	#package : 'Kudzu-Conversation'
}

{ #category : 'instance creation' }
KudzuContentBlock class >> from: anObject [
	"Answer anObject as a block: a block is itself, a Dictionary (the old representation) is converted."

	^ anObject isDictionary
		  ifTrue: [ self fromDictionary: anObject ]
		  ifFalse: [ anObject ]
]

{ #category : 'instance creation' }
KudzuContentBlock class >> fromDictionary: aDictionary [
	"Answer the block that the wire form aDictionary stands for."

	| type class |
	type := aDictionary at: 'type'.
	class := self allSubclasses detect: [ :each | each wireType notNil and: [ each wireType = type ] ] ifNone: [ KudzuRawBlock ].
	^ class new fillFrom: aDictionary
]

{ #category : 'wire format' }
KudzuContentBlock class >> wireFields [
	"A Dictionary from the keys of the wire form, other than 'type', to the accessors of the block that answer them (and, with a colon, set them)."

	^ Dictionary new
]

{ #category : 'wire format' }
KudzuContentBlock class >> wireFormOf: anObject [
	"Answer anObject as plain Dictionaries, Arrays and values, ready for JSON: blocks and messages are replaced by their wire forms, wherever they are in anObject."

	(anObject isKindOf: KudzuContentBlock) ifTrue: [ ^ anObject asDictionary ].
	(anObject isKindOf: KudzuMessage) ifTrue: [ ^ anObject asDictionary ].
	anObject isDictionary ifTrue: [
			| copy |
			copy := Dictionary new.
			anObject keysAndValuesDo: [ :key :value | copy at: key put: (self wireFormOf: value) ].
			^ copy ].
	(anObject isString or: [ anObject isSymbol ]) ifTrue: [ ^ anObject ].
	(anObject isKindOf: SequenceableCollection) ifTrue: [ ^ (anObject collect: [ :each | self wireFormOf: each ]) asArray ].
	^ anObject
]

{ #category : 'wire format' }
KudzuContentBlock class >> wireType [
	"The value of 'type' in the wire form. nil for blocks that keep their own (KudzuRawBlock)."

	^ nil
]

{ #category : 'comparing' }
KudzuContentBlock >> = anObject [

	^ self class == anObject class and: [ self asDictionary = anObject asDictionary ]
]

{ #category : 'wire format' }
KudzuContentBlock >> asDictionary [
	"Answer my wire form, a new Dictionary."

	| dictionary |
	dictionary := Dictionary new.
	self type ifNotNil: [ :type | dictionary at: 'type' put: type ].
	self class wireFields keysAndValuesDo: [ :key :accessor |
		(self perform: accessor) ifNotNil: [ :value | dictionary at: key put: (KudzuContentBlock wireFormOf: value) ] ].
	extras ifNotNil: [ extras keysAndValuesDo: [ :key :value | dictionary at: key put: value copy ] ].
	^ dictionary
]

{ #category : 'accessing' }
KudzuContentBlock >> extras [
	"The keys of the wire form that no accessor of mine knows."

	^ extras ifNil: [ extras := Dictionary new ]
]

{ #category : 'wire format' }
KudzuContentBlock >> fillFrom: aDictionary [
	"Take over the keys of the wire form aDictionary."

	aDictionary keysAndValuesDo: [ :key :value | self wireAt: key put: value ]
]

{ #category : 'comparing' }
KudzuContentBlock >> hash [

	^ self asDictionary hash
]

{ #category : 'testing' }
KudzuContentBlock >> isText [

	^ false
]

{ #category : 'testing' }
KudzuContentBlock >> isToolAddition [

	^ false
]

{ #category : 'testing' }
KudzuContentBlock >> isToolResult [

	^ false
]

{ #category : 'testing' }
KudzuContentBlock >> isToolUse [

	^ false
]

{ #category : 'copying' }
KudzuContentBlock >> postCopy [

	extras := extras copy
]

{ #category : 'accessing' }
KudzuContentBlock >> type [

	^ self class wireType
]

{ #category : 'wire format' }
KudzuContentBlock >> wireAt: aKey ifAbsent: aBlock [
	"The value of aKey in my wire form."

	| accessor |
	aKey = 'type' ifTrue: [ ^ self type ifNil: aBlock ].
	accessor := self class wireFields at: aKey ifAbsent: [ ^ extras ifNil: aBlock ifNotNil: [ extras at: aKey ifAbsent: aBlock ] ].
	^ (self perform: accessor) ifNil: aBlock
]

{ #category : 'wire format' }
KudzuContentBlock >> wireAt: aKey put: aValue [
	"Set aKey of my wire form. My type is fixed by my class."

	| accessor |
	aKey = 'type' ifTrue: [ ^ aValue ].
	accessor := self class wireFields at: aKey ifAbsent: [ ^ self extras at: aKey put: aValue ].
	self perform: (accessor , ':') asSymbol with: aValue.
	^ aValue
]
