"
I am a model that an agent talks to: its name, the settings of its requests, and the client of the API that serves it. A client holds what is shared by the models of one provider (the API key, where requests go); I hold what is particular to one model, so one configured client serves any number of models, and each agent has a model of its own that it can change without affecting others.

Subclasses are typed to the API of their client: KudzuClaudeModel for the Anthropic Messages API, KudzuOpenResponsesModel for the Open Responses API. Make one with a preset (KudzuClaudeModel opus, KudzuOpenResponsesModel deepseekPro) or with named:client:. Each preset answers a new model on the shared client of its provider. KudzuModel default is the model of a new agent.
"
Class {
	#name : 'KudzuModel',
	#superclass : 'Object',
	#instVars : [
		'name',
		'client',
		'maxTokens'
	],
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'instance creation' }
KudzuModel class >> default [
	"The model of a new agent."

	^ KudzuClaudeModel opus
]

{ #category : 'testing' }
KudzuModel class >> isAbstract [

	^ self == KudzuModel
]

{ #category : 'instance creation' }
KudzuModel class >> named: aString client: aClient [

	^ self new
		  name: aString;
		  client: aClient;
		  yourself
]

{ #category : 'accessing' }
KudzuModel >> client [
	"The client of the API that serves me. It may be shared with other models."

	^ client
]

{ #category : 'accessing' }
KudzuModel >> client: aClient [

	client := aClient
]

{ #category : 'requesting' }
KudzuModel >> complete: messages system: systemText tools: toolSpecs betas: betaNames [
	"Send one request to me and answer its reply as the Messages API would: a Dictionary with content blocks and a stop reason. messages are KudzuMessages (Dictionaries in the shape of the Messages API work too); systemText and toolSpecs are in the shape of the Messages API. betaNames are the Messages API beta features the request uses."

	^ client
		  complete: messages
		  system: systemText
		  tools: toolSpecs
		  betas: betaNames
		  for: self
]

{ #category : 'initialization' }
KudzuModel >> initialize [

	super initialize.
	maxTokens := 16000
]

{ #category : 'accessing' }
KudzuModel >> maxTokens [
	"The most tokens a reply may have."

	^ maxTokens
]

{ #category : 'accessing' }
KudzuModel >> maxTokens: anInteger [

	maxTokens := anInteger
]

{ #category : 'accessing' }
KudzuModel >> name [
	"The name the API knows the model by."

	^ name
]

{ #category : 'accessing' }
KudzuModel >> name: aString [

	name := aString
]

{ #category : 'printing' }
KudzuModel >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		print: name;
		nextPut: $)
]

{ #category : 'testing' }
KudzuModel >> supportsToolSearch [
	"Whether I can defer tools and let the model find them with the tool_search_tool_bm25 server tool. Without it, the agent sends every tool loaded."

	^ client supportsToolSearch
]
