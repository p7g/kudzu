"
I am what the clients of the model APIs have in common: the model, the token limit, the API key and where requests go, and how a request is posted and its errors signaled.

The agent talks to its client in the shape of the Anthropic Messages API: it sends a conversation of messages with content blocks, and expects a reply with content blocks and a stop reason. A subclass for another API translates both ways (see KudzuResponsesClient).

The API key comes from the environment variable named by apiKeyVariable unless one is set explicitly with apiKey:.

An error answer from an API is signaled as a KudzuApiError; the agent decides whether to retry it.
"
Class {
	#name : 'KudzuClient',
	#superclass : 'Object',
	#instVars : [
		'apiKey',
		'apiKeyVariable',
		'model',
		'maxTokens',
		'baseUrl'
	],
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'testing' }
KudzuClient class >> isAbstract [

	^ self == KudzuClient
]

{ #category : 'accessing' }
KudzuClient >> apiKey [

	^ apiKey ifNil: [
			  Smalltalk os environment at: apiKeyVariable ifAbsent: [
					  KudzuError signal: 'No API key. Set ' , apiKeyVariable
						  ,
						  ' before starting Pharo, or evaluate: Kudzu agent client apiKey: ''...''' ] ]
]

{ #category : 'accessing' }
KudzuClient >> apiKey: aString [

	apiKey := aString
]

{ #category : 'accessing' }
KudzuClient >> apiKeyVariable [
	"The name of the environment variable that holds the API key, unless one is set with apiKey:."

	^ apiKeyVariable
]

{ #category : 'accessing' }
KudzuClient >> apiKeyVariable: aString [

	apiKeyVariable := aString
]

{ #category : 'accessing' }
KudzuClient >> apiName [
	"The name of the API, for error messages."

	^ self subclassResponsibility
]

{ #category : 'accessing' }
KudzuClient >> baseUrl [

	^ baseUrl
]

{ #category : 'accessing' }
KudzuClient >> baseUrl: aString [

	baseUrl := aString
]

{ #category : 'requesting' }
KudzuClient >> complete: messages system: systemText tools: toolSpecs [

	^ self
		  complete: messages
		  system: systemText
		  tools: toolSpecs
		  betas: #(  )
]

{ #category : 'requesting' }
KudzuClient >> complete: messages system: systemText tools: toolSpecs betas: betaNames [
	"Send one request to the model and answer its reply as the Messages API would: a Dictionary with content blocks and a stop reason. messages, systemText and toolSpecs are in the shape of the Messages API too. betaNames are the Messages API beta features the request uses."

	^ self subclassResponsibility
]

{ #category : 'private' }
KudzuClient >> errorMessageIn: json [

	^ [ (json at: 'error') at: 'message' ]
		  on: Error
		  do: [ :ex | json printString ]
]

{ #category : 'accessing' }
KudzuClient >> maxTokens [

	^ maxTokens
]

{ #category : 'accessing' }
KudzuClient >> maxTokens: anInteger [

	maxTokens := anInteger
]

{ #category : 'accessing' }
KudzuClient >> model [

	^ model
]

{ #category : 'accessing' }
KudzuClient >> model: aString [

	model := aString
]

{ #category : 'private' }
KudzuClient >> post: body to: aPath headers: headers [
	"Post body as JSON to aPath under baseUrl, with headers (a Dictionary), and answer the decoded JSON of the response. Signal a KudzuApiError if the API answers with an error."

	| http response contents json |
	http := ZnClient new.
	[
		http
			url: baseUrl , aPath;
			timeout: 600;
			yourself.
		headers keysAndValuesDo: [ :name :value |
			http headerAt: name put: value ].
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
					  self apiName , ' error (HTTP ' , response code printString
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
KudzuClient >> retryAfterIn: aResponse [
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

{ #category : 'testing' }
KudzuClient >> supportsToolSearch [
	"Answer whether the API can defer tools and let the model find them with the tool_search_tool_bm25 server tool. Without it, the agent sends every tool loaded."

	^ false
]
