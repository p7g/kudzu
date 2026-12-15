"
I test the models: their presets, the clients they share and the settings they hold instead of the clients.
"
Class {
	#name : 'KudzuModelTest',
	#superclass : 'TestCase',
	#category : 'Kudzu-Tests',
	#package : 'Kudzu-Tests'
}

{ #category : 'tests' }
KudzuModelTest >> testAgentsHaveModelsOfTheirOwn [

	| a b |
	a := KudzuAgent new.
	b := KudzuAgent new.
	a model maxTokens: 1.
	self deny: a model == b model.
	self deny: b model maxTokens = 1.
	self assert: a model client == b model client
]

{ #category : 'tests' }
KudzuModelTest >> testClientsHoldNoModelSettings [

	self deny: (KudzuClient allInstVarNames includes: #model).
	self deny: (KudzuClient allInstVarNames includes: #maxTokens).
	self
		assert: KudzuAnthropicClient new baseUrl
		equals: 'https://api.anthropic.com'.
	self
		assert: KudzuResponsesClient deepseek baseUrl
		equals: 'https://api.deepseek.com/v1'.
	self
		assert: KudzuResponsesClient openAI baseUrl
		equals: 'https://api.openai.com/v1'
]

{ #category : 'tests' }
KudzuModelTest >> testDefaultModelIsOfTheAgent [

	self
		assert: KudzuAgent new model class
		equals: KudzuModel default class.
	self
		assert: (KudzuAgent model: KudzuClaudeModel haiku) model name
		equals: KudzuClaudeModel haiku name
]

{ #category : 'tests' }
KudzuModelTest >> testEachPresetIsANewModel [

	| a b |
	a := KudzuClaudeModel opus.
	b := KudzuClaudeModel opus.
	a maxTokens: 1.
	self deny: a == b.
	self deny: b maxTokens = 1
]

{ #category : 'tests' }
KudzuModelTest >> testModelsAreTypedToTheirClient [

	self
		assert: KudzuClaudeModel opus client class
		equals: KudzuAnthropicClient.
	self
		assert: KudzuOpenResponsesModel deepseekPro client class
		equals: KudzuResponsesClient.
	self assert:
		KudzuOpenResponsesModel deepseekPro reasoningEffort isNil
]

{ #category : 'tests' }
KudzuModelTest >> testPresetsShareTheClientOfTheirProvider [

	self assert:
		KudzuClaudeModel opus client == KudzuClaudeModel haiku client.
	self assert:
		KudzuClaudeModel opus client == KudzuAnthropicClient default.
	self assert: KudzuOpenResponsesModel deepseekPro client
		== KudzuResponsesClient deepseek.
	self deny:
		KudzuResponsesClient deepseek == KudzuResponsesClient openAI
]

{ #category : 'tests' }
KudzuModelTest >> testToolSearchComesFromTheClient [

	self assert: KudzuClaudeModel opus supportsToolSearch.
	self deny: KudzuOpenResponsesModel deepseekPro supportsToolSearch
]
