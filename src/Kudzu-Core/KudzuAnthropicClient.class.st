"
I talk to the Anthropic Messages API.

The API key comes from the ANTHROPIC_API_KEY environment variable unless one is set explicitly:

	Kudzu agent client apiKey: 'sk-ant-...'.
	Kudzu agent client model: 'claude-sonnet-5-5'.

I mark the system prompt and the end of the conversation as cache breakpoints, so each step of a turn only pays full price for what is new. That only works while the tools and the system prompt stay the same from one request to the next: the cache matches requests by their prefix. The agent keeps them the same for a whole conversation anyway, because the model's thinking blocks are bound to them.

An error answer from the API is signaled as a KudzuApiError; the agent decides whether to retry it.
"
Class {
	#name : 'KudzuAnthropicClient',
	#superclass : 'Object',
	#instVars : [
		'apiKey',
		'model',
		'maxTokens',
		'baseUrl'
	],
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'accessing' }
KudzuAnthropicClient >> apiKey [

	^ apiKey ifNil: [
			  Smalltalk os environment at: 'ANTHROPIC_API_KEY' ifAbsent: [
					  KudzuError signal:
						  'No API key. Set ANTHROPIC_API_KEY before starting Pharo, or evaluate: Kudzu agent client apiKey: ''sk-ant-...''' ] ]
]

{ #category : 'accessing' }
KudzuAnthropicClient >> apiKey: aString [

	apiKey := aString
]

{ #category : 'accessing' }
KudzuAnthropicClient >> baseUrl: aString [

	baseUrl := aString
]

{ #category : 'requesting' }
KudzuAnthropicClient >> complete: messages system: systemText tools: toolSpecs [

	^ self
		  complete: messages
		  system: systemText
		  tools: toolSpecs
		  betas: #(  )
]

{ #category : 'requesting' }
KudzuAnthropicClient >> complete: messages system: systemText tools: toolSpecs betas: betaNames [
	"Send one request to the Messages API and answer the decoded response. betaNames are the beta features the request uses, sent in the anthropic-beta header."

	| body |
	body := Dictionary new
		        at: 'model' put: model;
		        at: 'max_tokens' put: maxTokens;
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

{ #category : 'private' }
KudzuAnthropicClient >> errorMessageIn: json [

	^ [ (json at: 'error') at: 'message' ]
		  on: Error
		  do: [ :ex | json printString ]
]

{ #category : 'initialization' }
KudzuAnthropicClient >> initialize [

	super initialize.
	model := 'claude-opus-5-5'.
	maxTokens := 16000.
	baseUrl := 'https://api.anthropic.com'
]

{ #category : 'accessing' }
KudzuAnthropicClient >> maxTokens [

	^ maxTokens
]

{ #category : 'accessing' }
KudzuAnthropicClient >> maxTokens: anInteger [

	maxTokens := anInteger
]

{ #category : 'accessing' }
KudzuAnthropicClient >> model [

	^ model
]

{ #category : 'accessing' }
KudzuAnthropicClient >> model: aString [

	model := aString
]

{ #category : 'private' }
KudzuAnthropicClient >> post: body betas: betaNames [

	| http response contents json |
	http := ZnClient new.
	[
		http
			url: baseUrl , '/v1/messages';
			headerAt: 'x-api-key' put: self apiKey;
			headerAt: 'anthropic-version' put: '2023-06-01';
			timeout: 600;
			yourself.
		betaNames isEmpty ifFalse: [
			http headerAt: 'anthropic-beta' put: (',' join: betaNames) ].
		http
			entity: (ZnEntity
					 with: (STONJSON toString: body)
					 type: ZnMimeType applicationJson);
			post.
		response := http response ] ensure: [ http close ].
	contents := response contents ifNil: [ '' ].
	contents isString ifFalse: [ contents := contents utf8Decoded ].
	json := [ STONJSON fromString: contents ]
		        on: Error
		        do: [ :ex | nil ].
	response isSuccess ifFalse: [
			^ KudzuApiError new
				  statusCode: response code;
				  retryAfter: (self retryAfterIn: response);
				  signal:
					  'Anthropic API error (HTTP ' , response code printString
					  , '): ' , (json
							   ifNil: [ contents first: (contents size min: 500) ]
							   ifNotNil: [ self errorMessageIn: json ]) ].
	json ifNil: [
			KudzuError signal:
				'Unreadable response (HTTP ' , response code printString , '): '
				, (contents first: (contents size min: 500)) ].
	^ json
]

{ #category : 'private' }
KudzuAnthropicClient >> retryAfterIn: aResponse [
	"Answer the seconds of the response's Retry-After header, or nil if it has none that is a number."

	| value |
	value := aResponse headers at: 'Retry-After' ifAbsent: [ ^ nil ].
	value := [ value trimBoth asNumber ]
		         on: Error
		         do: [ :ex | nil ].
	^ (value isNumber and: [ value >= 0 ])
		  ifTrue: [ value ]
		  ifFalse: [ nil ]
]

{ #category : 'private' }
KudzuAnthropicClient >> withCacheBreakpoint: messages [
	"Answer a copy of messages whose last content block is a cache breakpoint. Copy rather than modify, so that breakpoints don't pile up in the stored conversation (the API allows only four)."

	| copy last content block |
	copy := messages asArray copy.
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
