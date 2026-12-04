package demo

zero := test.zero()

one := test.one("a")

two := test.two("a", [1])

three := test.three("a", [1], {"k": null})

four := test.four("a", [1], {"k": null}, input)

nested := test.one(test.zero())

mocked if test.one("a") == "mock" with test.one as "mock"
