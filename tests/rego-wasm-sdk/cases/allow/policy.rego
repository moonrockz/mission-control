package demo

default allow := false

allow if input.user == "alice"

page := http.send({"method": "GET", "url": input.url})
