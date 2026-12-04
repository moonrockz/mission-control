package demo

role := data.roles[input.user]

users := count(data.roles)

missing := data.nothing
