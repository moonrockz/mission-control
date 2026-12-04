package demo

roles contains role if {
	some grant in input.grants
	grant.user == input.user
	some role in grant.roles
}

by_user[user] contains role if {
	some grant in input.grants
	user := grant.user
	some role in grant.roles
}

summary := {
	"roles": roles,
	"pairs": [{1, 2}, {"b", "a"}],
	"union": {1, 2} | {3},
	"both": {1, 2} & {2, 3},
	"minus": {1, 2} - {2},
	"empty": set(),
}
