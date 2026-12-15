"
I test the parts of the agent that don't need the network: tools and conversation bookkeeping.
"
Class {
	#name : 'KudzuAgentTest',
	#superclass : 'TestCase',
	#instVars : [
		'agent'
	],
	#category : 'Kudzu-Tests',
	#package : 'Kudzu-Tests'
}

{ #category : 'running' }
KudzuAgentTest >> setUp [

	super setUp.
	agent := KudzuAgent new
]

{ #category : 'running' }
KudzuAgentTest >> tearDown [

	agent reset.
	super tearDown
]

{ #category : 'tests' }
KudzuAgentTest >> testBlockedListenerHoldsUpOnlyItself [

	| gate received blocked recorder |
	gate := Semaphore new.
	received := OrderedCollection new.
	blocked := agent addListener: [ :kind :text | gate wait ].
	recorder := agent addListener: [ :kind :text | received add: text ].
	agent
		emit: #status text: 'one';
		emit: #status text: 'two'.
	self assert: (agent waitForListener: recorder seconds: 5).
	self assert: received asArray equals: #( 'one' 'two' ).
	self deny: (agent waitForListener: blocked seconds: 0.1).
	2 timesRepeat: [ gate signal ].
	self assert: (agent waitForListener: blocked seconds: 5)
]

{ #category : 'tests' }
KudzuAgentTest >> testBrokenListenerKeepsListening [

	| received block |
	received := OrderedCollection new.
	block := agent addListener: [ :kind :text |
			         text = 'bad' ifTrue: [ 1 / 0 ].
			         received add: text ].
	agent
		emit: #status text: 'bad';
		emit: #status text: 'good'.
	self assert: (agent waitForListener: block seconds: 5).
	self assert: received asArray equals: #( 'good' )
]

{ #category : 'tests' }
KudzuAgentTest >> testEvalTool [

	| output |
	output := agent toolbox run: 'eval' with: (Dictionary new
			           at: 'code' put: '3 + 4';
			           yourself).
	self assert: (output includesSubstring: 'Result: 7')
]

{ #category : 'tests' }
KudzuAgentTest >> testEvalToolThenStack [

	| output |
	agent toolbox run: 'eval' with: (Dictionary new
			 at: 'code' put: '1 / 0';
			 yourself).
	output := agent toolbox run: 'stack' with: (Dictionary new
			           at: 'job' put: 1;
			           yourself).
	self assert: (output includesSubstring: 'DoIt')
]

{ #category : 'tests' }
KudzuAgentTest >> testListenerGetsEventsInOrder [

	| received block |
	received := OrderedCollection new.
	block := agent addListener: [ :kind :text | received add: text ].
	1 to: 200 do: [ :i | agent emit: #status text: i printString ].
	self assert: (agent waitForListener: block seconds: 5).
	self
		assert: received asArray
		equals: ((1 to: 200) collect: [ :i | i printString ]) asArray
]

{ #category : 'tests' }
KudzuAgentTest >> testRemovedListenerHearsNothing [

	| received block |
	received := OrderedCollection new.
	block := agent addListener: [ :kind :text | received add: text ].
	agent removeListener: block.
	agent emit: #status text: 'gone'.
	(Delay forMilliseconds: 50) wait.
	self assert: received isEmpty
]

{ #category : 'tests' }
KudzuAgentTest >> testToolSpecsEncodeAsJson [

	| json |
	json := STONJSON toString: agent toolSpecs.
	self assert: (json includesSubstring: '"eval"').
	self assert: (json includesSubstring: '"restart_frame"')
]

{ #category : 'tests' }
KudzuAgentTest >> testUnknownTool [

	self assert:
		((agent toolbox run: 'nope' with: Dictionary new)
			 includesSubstring: 'Unknown tool')
]

{ #category : 'tests' }
KudzuAgentTest >> testUserTextAfterInterruptedToolUse [

	| last |
	agent conversation add: (Dictionary new
			 at: 'role' put: 'assistant';
			 at: 'content' put: { (Dictionary new
					  at: 'type' put: 'tool_use';
					  at: 'id' put: 'toolu_1';
					  at: 'name' put: 'eval';
					  at: 'input' put: Dictionary new;
					  yourself) };
			 yourself).
	agent addUserText: 'hello'.
	last := agent conversation last.
	self assert: (last at: 'role') equals: 'user'.
	self
		assert: ((last at: 'content') first at: 'tool_use_id')
		equals: 'toolu_1'.
	self assert: ((last at: 'content') last at: 'text') equals: 'hello'
]

{ #category : 'tests' }
KudzuAgentTest >> testUserTextMergesIntoPendingUserMessage [

	agent addUserText: 'one'.
	agent addUserText: 'two'.
	self assert: agent conversation size equals: 1.
	self assert: (agent conversation first at: 'content') size equals: 2
]
