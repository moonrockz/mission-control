package demo

texts := {
	"split": split("a,b,c", ","),
	"upper": upper("abc"),
	"trim": trim_space("  a "),
	"replace": replace("aXa", "X", "-"),
	"substring": substring("abcdef", 2, 3),
	"indexof": indexof("abc", "c"),
	"contains": contains("abc", "b"),
	"starts": startswith("abc", "ab"),
	"format": format_int(255, 16),
}

patterns := {
	"regex": regex.match(`^a+b$`, "aab"),
	"glob": glob.match("*.example.com", ["."], "api.example.com"),
}

codes := {
	"base64": base64.encode("é😀"),
	"decoded": base64.decode("w6nwn5iA"),
	"json": json.unmarshal(`{"a": [1, true]}`),
	"marshal": json.marshal({"a": [null]}),
}

collections := {
	"get": object.get(input, ["a", "b"], "default"),
	"remove": object.remove({"a": 1, "b": 2}, ["a"]),
	"merge": object.union({"a": {"x": 1}}, {"a": {"y": 2}}),
	"sort": sort([3, 1, 2]),
	"concat": array.concat([1], [2]),
	"slice": array.slice([1, 2, 3], 1, 3),
	"range": numbers.range(1, 4),
	"filter": json.filter({"a": {"b": 1, "c": 2}}, ["a/b"]),
	"type": type_name({1}),
}
