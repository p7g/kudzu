"
I am the front door to Kudzu. There is no global agent: each conversation is a KudzuAgent of its own, on a model of its own.

	Kudzu open.                              ""chat window on a new agent, with the default model""
	Kudzu openWith: KudzuClaudeModel haiku.  ""the same, with another model""
	Kudzu ask: 'Hello'.                      ""a new agent, asked from a Playground; its output goes to the Transcript. Answers the agent.""
	Kudzu ask: 'Hello' model: aModel.

An agent is stopped and reset with its own stop and reset, or with the Stop button of its window. The default model is KudzuModel default, and a client is configured once for all the models that use it (KudzuAnthropicClient default apiKey: '...').
"
Class {
	#name : 'Kudzu',
	#superclass : 'Object',
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'conversations' }
Kudzu class >> ask: aString [
	"Start a conversation with a new agent on the default model and answer the agent. Its output goes to the Transcript."

	^ self ask: aString model: KudzuModel default
]

{ #category : 'conversations' }
Kudzu class >> ask: aString model: aModel [
	"Start a conversation with a new agent on aModel and answer the agent. Its output goes to the Transcript."

	| agent |
	agent := KudzuAgent model: aModel.
	agent ask: aString.
	^ agent
]

{ #category : 'migrating' }
Kudzu class >> dropDictionaryCompatibility [
	"Take away the protocol 'dictionary compatibility' (at:, at:put:, at:ifAbsent:, includesKey:, keys) from KudzuMessage and the KudzuContentBlocks, which let code written for conversations of Dictionaries work. First migrates every agent, and refuses if one still holds a Dictionary as a message. Answer the selectors removed."

	| removed |
	self migrateAgents.
	(KudzuAgent allInstances anySatisfy: [ :agent |
		 (agent conversation isKindOf: OrderedCollection) and: [ agent conversation anySatisfy: [ :message | message isDictionary ] ] ])
		ifTrue: [ ^ self error: 'An agent still has Dictionaries in its conversation.' ].
	removed := OrderedCollection new.
	{
		KudzuMessage.
		KudzuContentBlock } do: [ :class |
			(class selectors select: [ :selector | (class >> selector) protocolName = 'dictionary compatibility' ]) do: [ :selector |
					class removeSelector: selector.
					removed add: class name , '>>' , selector ] ].
	^ removed
]

{ #category : 'migrating' }
Kudzu class >> migrateAgents [
	"Convert the conversation of every agent in the image to KudzuMessages, as each agent does by itself at its next step. Answer how many messages were converted. Agents that hold something else as their conversation (an instance made by an older shape of KudzuAgent) are skipped."

	^ KudzuAgent allInstances inject: 0 into: [ :count :agent |
			  (agent conversation isKindOf: OrderedCollection)
				  ifTrue: [ count + agent migrateConversation ]
				  ifFalse: [ count ] ]
]

{ #category : 'conversations' }
Kudzu class >> open [
	"Open a chat window on a new agent with the default model."

	^ self openWith: KudzuModel default
]

{ #category : 'conversations' }
Kudzu class >> openWith: aModel [
	"Open a chat window on a new agent with aModel."

	^ (Smalltalk at: #KudzuChatPresenter) openOn: (KudzuAgent model: aModel)
]
