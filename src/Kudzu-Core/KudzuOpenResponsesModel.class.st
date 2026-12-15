"
I am a model served by an API that follows Open Responses (see KudzuResponsesClient). reasoningEffort is how hard a reasoning model thinks: low, medium or high, or nil to leave it to the provider.
"
Class {
	#name : 'KudzuOpenResponsesModel',
	#superclass : 'KudzuModel',
	#instVars : [
		'reasoningEffort'
	],
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'presets' }
KudzuOpenResponsesModel class >> deepseekPro [

	^ self named: 'deepseek-v4-pro' client: KudzuResponsesClient deepseek
]

{ #category : 'instance creation' }
KudzuOpenResponsesModel class >> named: aString [
	"A model on the shared OpenAI client."

	^ self named: aString client: KudzuResponsesClient openAI
]

{ #category : 'accessing' }
KudzuOpenResponsesModel >> reasoningEffort [
	"How hard a reasoning model thinks: low, medium or high, or nil to leave it to the provider."

	^ reasoningEffort
]

{ #category : 'accessing' }
KudzuOpenResponsesModel >> reasoningEffort: aString [

	reasoningEffort := aString
]
