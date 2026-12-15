"
One message of a conversation: a role (user, assistant or system) and its content, a sequence of KudzuContentBlocks. A KudzuAgent keeps its conversation as an OrderedCollection of these. asDictionary answers the wire form, the shape of a message of the Messages API, which is what the clients send; KudzuMessage class>>fromDictionary: reads it. Keys no accessor knows go to extras, so a message read from the API goes back to it unchanged. A message of Dictionaries (from an older image, or added by a test) is converted by KudzuMessage class>>from: and KudzuAgent>>migrateConversation; Kudzu class>>migrateAgents does it for every agent.
"
Class {
	#name : 'KudzuMessage',
	#superclass : 'Object',
	#instVars : [
		'role',
		'blocks',
		'extras'
	],
	#category : 'Kudzu-Conversation',
	#package : 'Kudzu-Conversation'
}

{ #category : 'instance creation' }
KudzuMessage class >> assistant: aCollection [

	^ self role: 'assistant' blocks: aCollection
]

{ #category : 'instance creation' }
KudzuMessage class >> from: anObject [
	"Answer anObject as a message: a message is itself, a Dictionary (the old representation) is converted."

	^ anObject isDictionary
		  ifTrue: [ self fromDictionary: anObject ]
		  ifFalse: [ anObject ]
]

{ #category : 'instance creation' }
KudzuMessage class >> fromDictionary: aDictionary [
	"Answer the message that the wire form aDictionary stands for."

	^ self new fillFrom: aDictionary
]

{ #category : 'instance creation' }
KudzuMessage class >> role: aRole blocks: aCollection [

	^ self new
		  role: aRole;
		  blocks: aCollection;
		  yourself
]

{ #category : 'instance creation' }
KudzuMessage class >> system: aCollection [

	^ self role: 'system' blocks: aCollection
]

{ #category : 'instance creation' }
KudzuMessage class >> user: aCollection [

	^ self role: 'user' blocks: aCollection
]

{ #category : 'instance creation' }
KudzuMessage class >> userText: aString [

	^ self user: { (KudzuTextBlock text: aString) }
]

{ #category : 'comparing' }
KudzuMessage >> = anObject [

	^ self class == anObject class and: [ self asDictionary = anObject asDictionary ]
]

{ #category : 'accessing' }
KudzuMessage >> addBlock: aBlock [

	^ self blocks add: aBlock
]

{ #category : 'accessing' }
KudzuMessage >> addBlocks: aCollection [

	self blocks addAll: (aCollection collect: [ :each | KudzuContentBlock from: each ])
]

{ #category : 'wire format' }
KudzuMessage >> asDictionary [
	"Answer my wire form, a new Dictionary."

	| dictionary |
	dictionary := Dictionary new.
	role ifNotNil: [ dictionary at: 'role' put: role ].
	dictionary at: 'content' put: (self blocks collect: [ :each | each asDictionary ]) asArray.
	extras ifNotNil: [ extras keysAndValuesDo: [ :key :value | dictionary at: key put: value copy ] ].
	^ dictionary
]

{ #category : 'accessing' }
KudzuMessage >> blocks [

	^ blocks ifNil: [ blocks := OrderedCollection new ]
]

{ #category : 'accessing' }
KudzuMessage >> blocks: aStringOrCollection [
	"A String stands for one text block."

	blocks := aStringOrCollection isString
		          ifTrue: [ OrderedCollection with: (KudzuTextBlock text: aStringOrCollection) ]
		          ifFalse: [ (aStringOrCollection collect: [ :each | KudzuContentBlock from: each ]) asOrderedCollection ]
]

{ #category : 'accessing' }
KudzuMessage >> extras [
	"The keys of the wire form that no accessor of mine knows."

	^ extras ifNil: [ extras := Dictionary new ]
]

{ #category : 'wire format' }
KudzuMessage >> fillFrom: aDictionary [
	"Take over the keys of the wire form aDictionary."

	aDictionary keysAndValuesDo: [ :key :value | self wireAt: key put: value ]
]

{ #category : 'comparing' }
KudzuMessage >> hash [

	^ self asDictionary hash
]

{ #category : 'testing' }
KudzuMessage >> isAssistant [

	^ role = 'assistant'
]

{ #category : 'testing' }
KudzuMessage >> isSystem [

	^ role = 'system'
]

{ #category : 'testing' }
KudzuMessage >> isUser [

	^ role = 'user'
]

{ #category : 'copying' }
KudzuMessage >> postCopy [

	blocks := blocks ifNotNil: [ blocks collect: [ :each | each copy ] ].
	extras := extras copy
]

{ #category : 'accessing' }
KudzuMessage >> role [

	^ role
]

{ #category : 'accessing' }
KudzuMessage >> role: aString [

	role := aString
]

{ #category : 'accessing' }
KudzuMessage >> toolUses [
	"The tool calls in me."

	^ self blocks select: [ :each | each isToolUse ]
]

{ #category : 'wire format' }
KudzuMessage >> wireAt: aKey ifAbsent: aBlock [
	"The value of aKey in my wire form."

	aKey = 'role' ifTrue: [ ^ role ifNil: aBlock ].
	aKey = 'content' ifTrue: [ ^ self blocks asArray ].
	^ extras ifNil: aBlock ifNotNil: [ extras at: aKey ifAbsent: aBlock ]
]

{ #category : 'wire format' }
KudzuMessage >> wireAt: aKey put: aValue [
	"Set aKey of my wire form."

	aKey = 'role' ifTrue: [ ^ role := aValue ].
	aKey = 'content' ifTrue: [
			self blocks: aValue.
			^ aValue ].
	^ self extras at: aKey put: aValue
]
