# Spec Delta

## MODIFIED Requirements

### Requirement: Message of a call error
The library SHALL keep at most 1024 code points of a message of the guest or of the engine, and SHALL cut a longer message between two code points. IF a message has a surrogate that is not in a pair, THEN the library SHALL write the character U+FFFD in its place. IF a message has a control character, which is a character from U+0000 to U+001F or from U+007F to U+009F, THEN the library SHALL write the character U+FFFD in its place.

#### Scenario: Long message
- **WHEN** a guest reports an error with a message of 5000 letters
- **THEN** the call error has the first 1024 letters of the message

#### Scenario: Character outside the Basic Multilingual Plane at the cut
- **WHEN** a guest reports an error whose message is 1023 times the letter `a`, then the character `😀`, then the letter `b`
- **THEN** the message of the call error is 1023 times the letter `a` and then the character `😀`, and a program writes it as UTF-8 with no error

#### Scenario: Line end and escape character in a message
- **WHEN** a guest reports an error whose message is `no heading`, then a line end, then `docs/a.md: error forged`, then the character U+001B, then `[2J`
- **THEN** the message of the call error has the character U+FFFD in the place of the line end and in the place of U+001B, and it has no control character
