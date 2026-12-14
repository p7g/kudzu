"Format every method of the packages in KUDZU_SRC with Pharo's formatter and write them back out as Tonel into KUDZU_OUT.
Run by scripts/format.sh; see there."

| out env src dest packages changed skipped |
out := Stdio stdout.
env := Smalltalk os environment.
src := (env at: 'KUDZU_SRC') asFileReference.
dest := (env at: 'KUDZU_OUT') asFileReference.

[
[ Metacello new
	baseline: 'Kudzu';
	repository: 'tonel://' , src fullName;
	load ] on: Warning do: [ :warning | warning resume ].

packages := ((src directories select: [ :each | (each / 'package.st') exists ])
	collect: [ :each | each basename ]) sorted.
changed := OrderedCollection new.
skipped := OrderedCollection new.

packages do: [ :name |
	name asPackage methods do: [ :method | | formatted |
		formatted := method ast formattedCode.
		formatted = method sourceCode ifFalse: [
			"Only take the formatter's output if it means exactly the same code."
			(OCParser parseMethod: formatted) = method ast
				ifTrue: [
					method methodClass compile: formatted classified: method protocolName.
					changed add: method printString ]
				ifFalse: [ skipped add: method printString ] ] ] ].

dest ensureDeleteAll; ensureCreateDirectory.
packages do: [ :name | | package info version |
	package := MCPackage named: name.
	info := MCVersionInfo
		name: name , '-format.1'
		id: UUID new
		message: ''
		date: Date today
		time: Time now
		author: 'format'
		ancestors: #()
		stepChildren: #().
	version := MCVersion package: package info: info snapshot: package snapshot dependencies: #().
	TonelWriter fileOut: version on: dest ].

changed do: [ :each | out << 'formatted ' << each; lf ].
skipped do: [ :each | out << 'SKIPPED (formatter changed the meaning) ' << each; lf ].
out << packages size printString << ' packages, ' << changed size printString << ' methods formatted, '
	<< skipped size printString << ' skipped'; lf; flush.
Smalltalk exitSuccess ]
	on: Error
	do: [ :error |
		out << 'format.st failed: ' << error description; lf; flush.
		Smalltalk exitFailure ]
