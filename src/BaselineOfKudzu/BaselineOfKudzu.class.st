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
				package: 'Kudzu-Core';
				package: 'Kudzu-UI' with: [ spec requires: #( 'Kudzu-Core' ) ];
				package: 'Kudzu-Tests' with: [ spec requires: #( 'Kudzu-Core' ) ].
			spec
				group: 'Core' with: #( 'Kudzu-Core' );
				group: 'default' with: #( 'Kudzu-Core' 'Kudzu-UI' 'Kudzu-Tests' ) ]
]
