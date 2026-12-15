"
I load Kudzu.

	Metacello new
		baseline: 'Kudzu';
		repository: 'gitlocal:///path/to/kudzu/src';
		load.
"
Class {
	#name : 'BaselineOfKudzu',
	#superclass : 'BaselineOf',
	#category : 'BaselineOfKudzu',
	#package : 'BaselineOfKudzu'
}

{ #category : 'baselines' }
BaselineOfKudzu >> baseline: spec [

	<baseline>
	spec for: #common do: [
			spec
				package: 'Kudzu-Conversation';
				package: 'Kudzu-Core' with: [ spec requires: #( 'Kudzu-Conversation' ) ];
				package: 'Kudzu-UI' with: [ spec requires: #( 'Kudzu-Core' ) ];
				package: 'Kudzu-Tests' with: [ spec requires: #( 'Kudzu-Core' 'Kudzu-Conversation' ) ].
			spec
				group: 'Core' with: #( 'Kudzu-Conversation' 'Kudzu-Core' );
				group: 'default' with: #( 'Kudzu-Conversation' 'Kudzu-Core' 'Kudzu-UI' 'Kudzu-Tests' ) ]
]
