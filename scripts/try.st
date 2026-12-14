"Run by scripts/try.sh; see there. Loads Kudzu, then has a real model do three small things. Exit 1 if a check fails."

| out env src |
out := Stdio stdout.
env := Smalltalk os environment.
src := (env at: 'KUDZU_SRC') asFileReference.

[
[ Metacello new
	baseline: 'Kudzu';
	repository: 'tonel://' , src fullName;
	load ] on: Warning do: [ :warning | warning resume ].

"Kudzu's classes exist only now, so the rest is compiled now too."
Smalltalk compiler evaluate: '
| out env agent checks check turn job printer |
out := ZnCharacterWriteStream on: Stdio stdout encoding: ''utf8''.
env := Smalltalk os environment.

"A client that also prints how many tokens each request used."
(KudzuAnthropicClient << #KudzuTryClient package: ''Kudzu-Try'') install.
(Smalltalk at: #KudzuTryClient) compile: ''complete: messages system: systemText tools: toolSpecs
	| response usage |
	response := super complete: messages system: systemText tools: toolSpecs.
	usage := response at: ''''usage'''' ifAbsent: [ Dictionary new ].
	Stdio stdout
		<< ''''   [tokens] input '''' << (usage at: ''''input_tokens'''' ifAbsent: [ 0 ]) printString
		<< '''', cache write '''' << (usage at: ''''cache_creation_input_tokens'''' ifAbsent: [ 0 ]) printString
		<< '''', cache read '''' << (usage at: ''''cache_read_input_tokens'''' ifAbsent: [ 0 ]) printString
		<< '''', output '''' << (usage at: ''''output_tokens'''' ifAbsent: [ 0 ]) printString; lf; flush.
	^ response''.

"A method with a bug, for the agent to fix and continue."
(Object << #KzTryTarget package: ''Kudzu-Try'') install.
(Smalltalk at: #KzTryTarget) compile: ''mean: aCollection
	^ (aCollection inject: 0 into: [ :sum :each | sum + each ]) / (aCollection size - aCollection size)''.

agent := KudzuAgent new.
agent client: ((Smalltalk at: #KudzuTryClient) new
	model: (env at: ''KUDZU_MODEL'');
	baseUrl: (env at: ''KUDZU_BASE_URL'' ifAbsent: [ ''https://api.anthropic.com'' ]);
	yourself).
"Print events here rather than through the Transcript logger, so that they can be waited for."
((agent instVarNamed: ''listeners'') collect: [ :each | each block ]) do: [ :each | agent removeListener: each ].
printer := agent addListener: [ :kind :text |
	out << ''['' << kind << ''] '' << ((text size > 1500) ifTrue: [ (text first: 1500) , '''' ...'''' ] ifFalse: [ text ]); lf; flush ].
out << ''Model: '' << agent client model; lf; lf; flush.

checks := OrderedCollection new.
check := [ :name :aBoolean |
	checks add: name -> aBoolean.
	out lf.
	out << (aBoolean ifTrue: [ ''PASS '' ] ifFalse: [ ''FAIL '' ]) << name; lf; lf; flush ].
turn := [ :text |
	out << ''=== '' << text; lf; flush.
	agent runTurn: text.
	agent waitForListener: printer seconds: 5 ].

turn value: ''Use eval to work out 3 + 4, and answer with just the number.''.
check value: ''eval'' value: (agent jobs anySatisfy: [ :each | each result = 7 ]).

turn value: ''Evaluate: KzTryTarget new mean: #(2 4 6). It fails. Fix KzTryTarget>>mean:, then restart its frame so that the same job finishes. Do not start a new job to get the answer.''.
job := (agent jobs values select: [ :each | each source includesSubstring: ''new mean:'' ]) detectMin: [ :each | each id ].
check value: ''fix and continue (the first job finishes with 4)'' value: (job notNil and: [ job state = #finished and: [ job result = 4 ] ]).

turn value: ''Give yourself a new tool named image_version that answers SystemVersion current printString. Then call that tool and tell me what it answered.''.
check value: ''grow a tool'' value: ((agent toolSpecs anySatisfy: [ :each | (each at: ''name'') = ''image_version'' ])
	and: [ agent conversation anySatisfy: [ :message |
		(message at: ''content'') isArray and: [ (message at: ''content'') anySatisfy: [ :block |
			(block at: ''type'') = ''tool_use'' and: [ (block at: ''name'') = ''image_version'' ] ] ] ] ]).

agent reset.
out << (checks count: [ :each | each value ]) printString << '' of '' << checks size printString << '' checks passed''; lf; flush.
(checks allSatisfy: [ :each | each value ])
	ifTrue: [ Smalltalk exitSuccess ]
	ifFalse: [ Smalltalk exitFailure ]' ]
	on: Error
	do: [ :error |
		out << 'try.st failed: ' << error description; lf.
		(error signalerContext stack first: 15) do: [ :context | out << '  ' << context printString; lf ].
		out flush.
		Smalltalk exitFailure ]
