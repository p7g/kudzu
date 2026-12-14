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
KudzuAgentTest >> testToolSpecsEncodeAsJson [

	| json |
	json := STONJSON toString: agent toolSpecs.
	self assert: (json includesSubstring: '"eval"').
	self assert: (json includesSubstring: '"restart_frame"')
]

{ #category : 'tests' }
KudzuAgentTest >> testUnknownTool [

	self assert:
		((agent toolbox run: 'nope' with: Dictionary new) includesSubstring:
			 'Unknown tool')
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
