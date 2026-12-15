"
I talk to the Anthropic Messages API.

The API key comes from the ANTHROPIC_API_KEY environment variable unless one is set explicitly on the client that the Claude models share (KudzuAnthropicClient default apiKey: 'sk-ant-...'). The model, such as KudzuClaudeModel sonnet, is not mine: it belongs to the agent (see KudzuModel).

I mark the system prompt and the end of the conversation as cache breakpoints, so each step of a turn only pays full price for what is new. That only works while the tools and the system prompt stay the same from one request to the next: the cache matches requests by their prefix. The agent keeps them the same for a whole conversation anyway, because the model's thinking blocks are bound to them.

The agent speaks the Messages API, so I send its conversation as it is.
"
Class {
	#name : 'KudzuAnthropicClient',
	#superclass : 'KudzuClient',
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'shared clients' }
KudzuAnthropicClient class >> default [
	"The client that the Claude models share."

	^ self sharedAt: #anthropic ifAbsentPut: [ self new ]
]

{ #category : 'accessing' }
KudzuAnthropicClient >> apiName [

	^ 'Anthropic API'
]

{ #category : 'requesting' }
KudzuAnthropicClient >> complete: messages system: systemText tools: toolSpecs betas: betaNames for: aModel [
	"Send one request to the Messages API and answer the decoded response. betaNames are the beta features the request uses, sent in the anthropic-beta header."

	| body |
	body := Dictionary new
		        at: 'model' put: aModel name;
		        at: 'max_tokens' put: aModel maxTokens;
		        at: 'system' put: { (Dictionary new
				         at: 'type' put: 'text';
				         at: 'text' put: systemText;
				         at: 'cache_control' put: self ephemeral;
				         yourself) };
		        at: 'messages' put: (self withCacheBreakpoint: messages);
		        yourself.
	toolSpecs isEmpty ifFalse: [ body at: 'tools' put: toolSpecs asArray ].
	^ self post: body betas: betaNames
]

{ #category : 'private' }
KudzuAnthropicClient >> ephemeral [

	^ Dictionary new
		  at: 'type' put: 'ephemeral';
		  yourself
]

{ #category : 'initialization' }
KudzuAnthropicClient >> initialize [

	super initialize.
	apiKeyVariable := 'ANTHROPIC_API_KEY'.
	baseUrl := 'https://api.anthropic.com'
]

{ #category : 'private' }
KudzuAnthropicClient >> post: body betas: betaNames [

	| headers |
	headers := Dictionary new
		           at: 'x-api-key' put: self apiKey;
		           at: 'anthropic-version' put: '2023-06-01';
		           yourself.
	betaNames isEmpty ifFalse: [ headers at: 'anthropic-beta' put: (',' join: betaNames) ].
	^ self post: body to: '/v1/messages' headers: headers
]

{ #category : 'testing' }
KudzuAnthropicClient >> supportsToolSearch [

	^ true
]

{ #category : 'private' }
KudzuAnthropicClient >> withCacheBreakpoint: messages [
	"Answer a copy of messages whose last content block is a cache breakpoint. Copy rather than modify, so that breakpoints don't pile up in the stored conversation (the API allows only four)."

	| copy last content block |
	copy := (KudzuContentBlock wireFormOf: messages) copy.
	copy isEmpty ifTrue: [ ^ copy ].
	last := copy last copy.
	content := last at: 'content'.
	content isString ifTrue: [
			content := { (Dictionary new
				            at: 'type' put: 'text';
				            at: 'text' put: content;
				            yourself) } ].
	content isEmpty ifTrue: [ ^ copy ].
	content := content copy.
	block := content last copy.
	block at: 'cache_control' put: self ephemeral.
	content at: content size put: block.
	last at: 'content' put: content.
	copy at: copy size put: last.
	^ copy
]
