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

{ #category : 'conversations' }
Kudzu class >> open [
	"Open a chat window on a new agent with the default model."

	^ self openWith: KudzuModel default
]

{ #category : 'conversations' }
Kudzu class >> openWith: aModel [
	"Open a chat window on a new agent with aModel."

	^ (Smalltalk at: #KudzuChatPresenter) openOn:
		  (KudzuAgent model: aModel)
]
