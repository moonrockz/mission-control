package demo

import data.lib

default level := "none"

level := "high" if {
	input.score > 80
} else := "middle" if {
	input.score > 40
}

double(x) := y if y := x * 2

doubled := [double(n) | some n in input.numbers]

squares := {n: square |
	some n in input.numbers
	square := n * n
}

all_small if every n in input.numbers { n < 10 }

has_even if {
	some n in input.numbers
	n % 2 == 0
}

no_even if not has_even

mocked := found if found := level with input.score as 90

from_lib := lib.greet(input.name)

walked contains path if {
	walk(input.tree, [path, value])
	value == 1
}
