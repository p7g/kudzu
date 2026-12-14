"
I talk to the Anthropic Messages API.

The API key comes from the ANTHROPIC_API_KEY environment variable unless one is set explicitly:

	Kudzu agent client apiKey: 'sk-ant-...'.
	Kudzu agent client model: 'claude-sonnet-5-5'.

I mark the system prompt and the end of the conversation as cache breakpoints, so each step of a turn only pays full price for what is new.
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
	"Send one request to the Messages API and answer the decoded response."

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
	^ self post: body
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
KudzuAnthropicClient >> post: body [

	| http response contents json |
	http := ZnClient new.
	[
		http
			url: baseUrl , '/v1/messages';
			headerAt: 'x-api-key' put: self apiKey;
			headerAt: 'anthropic-version' put: '2023-06-01';
			timeout: 600;
			entity: (ZnEntity
					 with: (STONJSON toString: body)
					 type: ZnMimeType applicationJson);
			post.
		response := http response ] ensure: [ http close ].
	contents := response contents ifNil: [ '' ].
	contents isString ifFalse: [ contents := contents utf8Decoded ].
	json := [ STONJSON fromString: contents ]
		        on: Error
		        do: [ :ex |
				        KudzuError signal:
					        'Unreadable response (HTTP ' , response code printString
					        , '): ' , (contents first: (contents size min: 500)) ].
	response isSuccess ifFalse: [
			KudzuError signal:
				'Anthropic API error (HTTP ' , response code printString , '): '
				, (self errorMessageIn: json) ].
	^ json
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
