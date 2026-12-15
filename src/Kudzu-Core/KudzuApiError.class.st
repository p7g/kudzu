"
I am an error answer from the Messages API. I know its HTTP status code and, if the API sent a Retry-After header, how many seconds it asked for before the next try.
"
Class {
	#name : 'KudzuApiError',
	#superclass : 'KudzuError',
	#instVars : [
		'statusCode',
		'retryAfter'
	],
	#category : 'Kudzu-Core',
	#package : 'Kudzu-Core'
}

{ #category : 'testing' }
KudzuApiError >> isRetryable [
	"Request timeout, conflict, rate limit and server errors (529 is overloaded) can succeed on a later try. Anything else is a problem with the request itself."

	^ statusCode notNil and: [
		  (#( 408 409 429 ) includes: statusCode) or: [ statusCode >= 500 ] ]
]

{ #category : 'accessing' }
KudzuApiError >> retryAfter [
	"Seconds the API asked us to wait, or nil."

	^ retryAfter
]

{ #category : 'accessing' }
KudzuApiError >> retryAfter: seconds [

	retryAfter := seconds
]

{ #category : 'accessing' }
KudzuApiError >> statusCode [

	^ statusCode
]

{ #category : 'accessing' }
KudzuApiError >> statusCode: anInteger [

	statusCode := anInteger
]
