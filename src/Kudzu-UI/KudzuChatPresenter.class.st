"
I am a minimal chat window for Kudzu. Open me with:

	Kudzu open
"
Class {
	#name : 'KudzuChatPresenter',
	#superclass : 'SpPresenter',
	#instVars : [
		'agent',
		'listener',
		'log',
		'input',
		'stopButton'
	],
	#category : 'Kudzu-UI',
	#package : 'Kudzu-UI'
}

{ #category : 'instance creation' }
KudzuChatPresenter class >> openOn: aKudzuAgent [

	^ self new
		  setAgent: aKudzuAgent;
		  open;
		  yourself
]

{ #category : 'private' }
KudzuChatPresenter >> append: aString [

	log text: log text asString , aString , String cr , String cr
]

{ #category : 'layout' }
KudzuChatPresenter >> defaultLayout [

	^ SpBoxLayout newTopToBottom
		  add: log;
		  add: (SpBoxLayout newLeftToRight
				   add: input;
				   add: stopButton expand: false;
				   yourself)
		  expand: false;
		  yourself
]

{ #category : 'private' }
KudzuChatPresenter >> format: aKind text: aString [

	| text |
	text := (aString size > 1500 and: [
		         aKind == #tool or: [
			         aKind == #result or: [ aKind == #error ] ] ])
		        ifTrue: [ (aString first: 1500) , ' ...' ]
		        ifFalse: [ aString ].
	aKind == #user ifTrue: [ ^ 'you: ' , text ].
	aKind == #assistant ifTrue: [ ^ 'kudzu: ' , text ].
	aKind == #tool ifTrue: [ ^ '  > ' , text ].
	aKind == #result ifTrue: [ ^ '  < ' , text ].
	aKind == #error ifTrue: [ ^ 'error: ' , text ].
	^ '-- ' , text
]

{ #category : 'initialization' }
KudzuChatPresenter >> initializePresenters [

	log := self newText.
	log beNotEditable.
	input := self newTextInput.
	input placeholder: 'Talk to Kudzu'.
	input whenSubmitDo: [ :text | self submit: text ].
	stopButton := self newButton.
	stopButton
		label: 'Stop';
		action: [ agent ifNotNil: [ agent stop ] ]
]

{ #category : 'initialization' }
KudzuChatPresenter >> initializeWindow: aWindowPresenter [

	aWindowPresenter
		title: 'Kudzu';
		initialExtent: 800 @ 600;
		whenClosedDo: [ agent ifNotNil: [ agent removeListener: listener ] ]
]

{ #category : 'initialization' }
KudzuChatPresenter >> setAgent: aKudzuAgent [

	agent := aKudzuAgent.
	listener := [ :kind :text | self show: kind text: text ].
	agent addListener: listener
]

{ #category : 'private' }
KudzuChatPresenter >> show: aKind text: aString [
	"Listeners are called from a process of their own, so hand the update to the UI process."

	| line |
	line := self format: aKind text: aString.
	UIManager default defer: [ self append: line ]
]

{ #category : 'actions' }
KudzuChatPresenter >> submit: aText [

	| text |
	text := aText asString trimBoth.
	text isEmpty ifTrue: [ ^ self ].
	agent isBusy ifTrue: [
		^ self append: '-- Still working. Wait, or press Stop.' ].
	input text: ''.
	agent ask: text
]
