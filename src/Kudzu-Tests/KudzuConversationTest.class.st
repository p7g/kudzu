"
Tests of KudzuMessage and the KudzuContentBlocks: the wire form round-trips, and the dictionary compatibility protocol (Kudzu class>>dropDictionaryCompatibility removes it, with its tests) lets old code work.
"
Class {
	#name : 'KudzuConversationTest',
	#superclass : 'TestCase',
	#category : 'Kudzu-Tests',
	#package : 'Kudzu-Tests'
}

{ #category : 'tests' }
KudzuConversationTest >> testBlockAccessors [

	| message use |
	message := KudzuMessage fromDictionary: self wireMessage.
	use := message toolUses first.
	self assert: use name equals: 'eval'.
	self assert: use id equals: 't1'.
	self assert: use input equals: (Dictionary new
			 at: 'code' put: '1';
			 yourself).
	self assert: use extras keys asArray equals: #( 'arguments' ).
	self assert: (message blocks at: 4) isError equals: false.
	self assert: (message blocks at: 5) isError.
	self assert: (message blocks at: 2) text equals: 'hi'.
	self assert: (message blocks at: 6) definition equals: (Dictionary new
			 at: 'name' put: 'n';
			 yourself)
]

{ #category : 'tests' }
KudzuConversationTest >> testBlockWithoutTypeIsAnError [

	self
		should: [
				KudzuContentBlock fromDictionary: (Dictionary new
						 at: 'text' put: 'no type';
						 yourself) ]
		raise: KeyNotFound
]

{ #category : 'tests' }
KudzuConversationTest >> testCacheBreakpointIsTheSameForObjectsAndDictionaries [

	| client objects dictionaries |
	client := KudzuAnthropicClient new.
	objects := { (KudzuMessage fromDictionary: self wireMessage) }.
	dictionaries := { self wireMessage }.
	self assert: (client withCacheBreakpoint: objects) equals: (client withCacheBreakpoint: dictionaries).
	self assert: ((client withCacheBreakpoint: objects) first at: 'content') last isDictionary.
	self assert: objects first blocks last extras isEmpty
]

{ #category : 'tests' }
KudzuConversationTest >> testCopyIsIndependent [

	| message copy |
	message := KudzuMessage userText: 'one'.
	copy := message copy.
	copy addBlock: (KudzuTextBlock text: 'two').
	copy blocks first text: 'changed'.
	self assert: message blocks size equals: 1.
	self assert: message blocks first text equals: 'one'
]

{ #category : 'tests' }
KudzuConversationTest >> testCopyOfBlockKeepsExtrasApart [

	| block copy |
	block := KudzuTextBlock text: 'one'.
	copy := block copy.
	copy extras at: 'cache_control' put: 'x'.
	self assert: block extras isEmpty.
	self assert: copy extras size equals: 1
]

{ #category : 'tests' }
KudzuConversationTest >> testEqualityIsByWireForm [

	self assert: (KudzuMessage fromDictionary: self wireMessage) equals: (KudzuMessage fromDictionary: self wireMessage).
	self deny: (KudzuMessage userText: 'a') = (KudzuMessage userText: 'b')
]

{ #category : 'tests' }
KudzuConversationTest >> testStringContentIsOneTextBlock [

	| message |
	message := KudzuMessage fromDictionary: (Dictionary new
			            at: 'role' put: 'user';
			            at: 'content' put: 'hello';
			            yourself).
	self assert: message blocks size equals: 1.
	self assert: message blocks first isText.
	self assert: message blocks first text equals: 'hello'.
	self assert: message isUser
]

{ #category : 'tests' }
KudzuConversationTest >> testWireFormOfFindsBlocksInsideDictionaries [

	| mixed wire |
	mixed := Dictionary new
		         at: 'role' put: 'user';
		         at: 'content' put: { (KudzuTextBlock text: 'hi') };
		         yourself.
	wire := KudzuContentBlock wireFormOf: {
			        mixed.
			        (KudzuMessage userText: 'there') }.
	self assert: wire first equals: (Dictionary new
			 at: 'role' put: 'user';
			 at: 'content' put: { (Dictionary new
					  at: 'type' put: 'text';
					  at: 'text' put: 'hi';
					  yourself) };
			 yourself).
	self assert: (wire second at: 'content') first isDictionary
]

{ #category : 'tests' }
KudzuConversationTest >> testWireFormRoundTrips [

	| message |
	message := KudzuMessage fromDictionary: self wireMessage.
	self assert: message asDictionary equals: self wireMessage.
	self assert: message role equals: 'assistant'.
	self assert: (message blocks collect: #class) equals: (OrderedCollection withAll: {
				 KudzuRawBlock.
				 KudzuTextBlock.
				 KudzuToolUseBlock.
				 KudzuToolResultBlock.
				 KudzuToolResultBlock.
				 KudzuToolAdditionBlock })
]

{ #category : 'fixtures' }
KudzuConversationTest >> wireMessage [
	"A message of every kind of block, with keys that no accessor knows."

	^ Dictionary new
		  at: 'role' put: 'assistant';
		  at: 'extra' put: 5;
		  at: 'content' put: {
				  (Dictionary new
					   at: 'type' put: 'thinking';
					   at: 'thinking' put: 'hm';
					   at: 'signature' put: 'abc';
					   yourself).
				  (Dictionary new
					   at: 'type' put: 'text';
					   at: 'text' put: 'hi';
					   at: 'cache_control' put: (Dictionary new
							    at: 'type' put: 'ephemeral';
							    yourself);
					   yourself).
				  (Dictionary new
					   at: 'type' put: 'tool_use';
					   at: 'id' put: 't1';
					   at: 'name' put: 'eval';
					   at: 'arguments' put: '{"code":"1"}';
					   at: 'input' put: (Dictionary new
							    at: 'code' put: '1';
							    yourself);
					   yourself).
				  (Dictionary new
					   at: 'type' put: 'tool_result';
					   at: 'tool_use_id' put: 't1';
					   at: 'content' put: 'x';
					   at: 'is_error' put: false;
					   yourself).
				  (Dictionary new
					   at: 'type' put: 'tool_result';
					   at: 'tool_use_id' put: 't2';
					   at: 'is_error' put: true;
					   at: 'content' put: { (Dictionary new
							    at: 'type' put: 'text';
							    at: 'text' put: 'z';
							    yourself) };
					   yourself).
				  (Dictionary new
					   at: 'type' put: 'tool_addition';
					   at: 'tool' put: (Dictionary new
							    at: 'type' put: 'tool_definition';
							    at: 'definition' put: (Dictionary new
									     at: 'name' put: 'n';
									     yourself);
							    yourself);
					   yourself) };
		  yourself
]
