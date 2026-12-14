"Load the packages in KUDZU_SRC and run the tests in them. Exit 1 if any test fails.
Run by scripts/test.sh; see there."

| out src packages classes passed failed |
out := Stdio stdout.
src := (Smalltalk os environment at: 'KUDZU_SRC') asFileReference.

[
[ Metacello new
	baseline: 'Kudzu';
	repository: 'tonel://' , src fullName;
	load ] on: Warning do: [ :warning | warning resume ].

packages := (src directories select: [ :each | (each / 'package.st') exists ])
	collect: [ :each | each basename asPackage ].
classes := (packages flatCollect: [ :each | each definedClasses ]) select: [ :each |
	(each inheritsFrom: TestCase) and: [ each isAbstract not ] ].
passed := 0.
failed := 0.

(classes sorted: [ :a :b | a name <= b name ]) do: [ :class |
	class testSelectors sorted do: [ :selector | | result |
		"Name the test before running it, so that a log shows where the image stopped if it dies."
		out lf. out << 'test ' << class name << '>>' << selector; lf; flush.
		result := class run: selector.
		result hasPassed
			ifTrue: [ passed := passed + 1 ]
			ifFalse: [
				failed := failed + 1.
				out << (result hasErrors ifTrue: [ 'ERROR ' ] ifFalse: [ 'FAIL  ' ])
					<< class name << '>>' << selector; lf.
				"Run it again outside the runner to show where it went wrong."
				[ (class selector: selector) debug ]
					on: Exception
					do: [ :exception |
						out << '    ' << exception class name << ': '
							<< (exception messageText ifNil: [ '' ]); lf.
						(exception signalerContext stack first: 8) do: [ :context |
							out << '      ' << context printString; lf ].
						exception return: nil ] ] ] ].

out lf. out << passed printString << ' passed, ' << failed printString << ' failed'; lf; flush.
failed = 0
	ifTrue: [ Smalltalk exitSuccess ]
	ifFalse: [ Smalltalk exitFailure ] ]
	on: Error
	do: [ :error |
		out << 'test.st failed: ' << error description; lf.
		error signalerContext stack do: [ :context | out << '  ' << context printString; lf ].
		out flush.
		Smalltalk exitFailure ]
