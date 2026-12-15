"
I am a Claude model, served by the Anthropic Messages API. My presets (opus, sonnet, haiku) use the shared client KudzuAnthropicClient default.
"
Class {
	#name : 'KudzuClaudeModel',
	#superclass : 'KudzuModel',
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'presets' }
KudzuClaudeModel class >> haiku [

	^ self named: 'claude-haiku-5-5'
]

{ #category : 'instance creation' }
KudzuClaudeModel class >> named: aString [
	"A Claude model on the shared Anthropic client."

	^ self named: aString client: KudzuAnthropicClient default
]

{ #category : 'presets' }
KudzuClaudeModel class >> opus [

	^ self named: 'claude-opus-5-5'
]

{ #category : 'presets' }
KudzuClaudeModel class >> sonnet [

	^ self named: 'claude-sonnet-5-5'
]
