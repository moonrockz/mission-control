# Certificates of the tests

`certificates/` has the certificate of a test server for `files.example.com`, its key, and
`company.pem`, the root certificate. They protect nothing: the key of the root certificate
does not exist any more, and only these tests trust it. `cert.pfx` has the same certificate and
key for a test server on Windows.
