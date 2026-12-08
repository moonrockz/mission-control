# numerics/decimal Specification

## Purpose

Gives each Mission Control library one exact decimal number, with no dependency on the policy engine: a canonical form, text in canonical and in plain notation, arithmetic, division with a rounding to decimal places, an order, rounding to decimal places, a JSON form and a generator for property tests.

Example: three parts of a document have the scores `99.5`, `100` and `87.5`. The sum is `287`. The module divides the sum by `3` with a rounding to two decimal places and gives `95.67`, writes it as the JSON string `"95.67"`, and reads that string back to an equal decimal.

## Requirements

### Requirement: Exact decimal in one canonical form
The numerics module SHALL represent a decimal number exactly, as a whole-number coefficient with no limit on the number of digits and a power of ten that is a 32-bit integer. The numerics module SHALL keep each decimal in one canonical form, so that two decimals with the same numeric value are equal and have the same hash.

#### Scenario: A sum has no rounding error
- **WHEN** a caller adds the decimals of the text `0.1` and `0.2`
- **THEN** the result is equal to the decimal of the text `0.3`

#### Scenario: Equal values are equal decimals
- **WHEN** a caller parses the text `1`, `1.0`, `1.000` and `1e0`
- **THEN** the four decimals are equal and have the same hash

#### Scenario: A large whole number keeps each digit
- **WHEN** a caller subtracts the decimal of `9007199254740992` from the decimal of `9007199254740993`
- **THEN** the result is the decimal of `1`

### Requirement: Range of the power of ten
WHILE the power of ten of each operand of an operation, and of the result that this specification states for the operation, has a magnitude of at most 1000000000, the numerics module SHALL give that result exactly, or SHALL raise the digit-limit error.

#### Scenario: A product with a large power of ten
- **WHEN** a caller makes the decimal of `1e32768` and squares the result fourteen times
- **THEN** the canonical text of the last square is `1e+536870912`, and each square is greater than the square before it

#### Scenario: Two decimals at opposite sides of the range
- **WHEN** a caller multiplies the fourteenth square of `1e32768` by the fourteenth square of `1e-32768`, and compares the two squares
- **THEN** the product is the decimal of `1`, and the first square is greater than the second square

#### Scenario: A sum in the range with too many digits
- **WHEN** a caller adds the decimal of `1` to the fourteenth square of `1e32768`
- **THEN** the module raises the digit-limit error, because the exact sum has 536870913 digits

### Requirement: Limit on the digits of an integer
The numerics module SHALL have one public limit, `max_digits`, of 10000000 decimal digits, the same on each target, and SHALL make no integer of more than 2 times `max_digits` plus 2 digits. IF the coefficient of a result, a parsed text, a converted whole number or a plain notation has more than `max_digits` digits, THEN the numerics module SHALL raise the digit-limit error `TooManyDigits`, with a number of digits above `max_digits` that the value has at least, in place of each other result.

#### Scenario: The limit and the error on each target
- **WHEN** a test on `wasm`, `wasm-gc`, `js` and `native` multiplies 320 decimals of `1e31250` to get the decimal of `1e+10000000`, and adds the decimal of `1` to that product times `0.1` and to that product
- **THEN** the first sum has 10000000 digits on each target, and the second addition raises `TooManyDigits` with the number 10000001 on each target

#### Scenario: A carry decides the limit
- **WHEN** a caller multiplies by `2`, and adds to itself, the decimal of `10^9999999 + 1` and the decimal of `10^10000000 - 1`, each with 10000000 digits
- **THEN** the two results of the first decimal have 10000000 digits, and each operation on the second decimal raises `TooManyDigits` with the number 10000001

#### Scenario: Rounding of a coefficient with the most digits
- **WHEN** a caller parses a point followed by 10000000 digits `9`, and asks for its value rounded, its ceiling, its floor and its value truncated, each with no number of places
- **THEN** the results are `1`, `1`, `0` and `0`, and the module raises no error

#### Scenario: A divisor that grows when it is scaled
- **WHEN** a caller takes `u` as the decimal of `10^9999999`, and divides `9u + 1` by `u + 1` with -1 places
- **THEN** the result is the decimal of `10`, and the module raises no error

#### Scenario: A whole number of any size above the limit
- **WHEN** a caller makes a decimal from the whole numbers `10^10000000`, which ends in a zero, and `10^10000000 + 1`, and from the whole number `10^9999999`
- **THEN** the module raises `TooManyDigits` for the first two, before a normalization, and gives the decimal of `1e9999999` for the third

#### Scenario: A whole number that is too large for the limit
- **WHEN** a caller asks for the fourteenth square of `1e32768` as a whole number of any size, and for its remainder by the decimal of `1`
- **THEN** the module raises `TooManyDigits` for each of the two, and makes no integer of 536870913 digits

#### Scenario: A small conversion needs no large integer
- **WHEN** a caller asks for the fourteenth square of `1e32768` as a 32-bit integer and as a 64-bit integer
- **THEN** the module gives no value for each of the two, and raises no error

#### Scenario: A parsed text with too many digits
- **WHEN** a caller parses a text of 10000001 digits `9`
- **THEN** the module raises `TooManyDigits` with the number 10000001

#### Scenario: The canonical text has no limit, and the plain notation has
- **WHEN** a caller multiplies the decimal of 10000000 digits `9` by `10`, and writes the result as canonical text and in plain notation
- **THEN** the canonical text has 10000000 digits `9` and then `0`, and the plain notation raises `TooManyDigits` with the number 10000001

#### Scenario: A different error of the operation comes first
- **WHEN** a caller asks for the remainder of the fourteenth square of `1e32768` and the decimal of `0`, and of the decimal of `1.5` and the fourteenth square
- **THEN** the module raises the division-by-zero error for the first, and the error for a remainder that is not of whole numbers for the second

### Requirement: Decimal text parsing
WHEN a caller parses text that has an optional sign `+` or `-`, ASCII digits on each side of an optional decimal point with at least one digit in total, and an optional exponent of a magnitude of at most 32768, the numerics module SHALL give the decimal with the value of the text, or SHALL raise the digit-limit error. IF the text does not have this form, THEN the numerics module SHALL raise a typed error that holds the text.

#### Scenario: Text with a sign, a fraction and an exponent
- **WHEN** a caller parses the text `-12.50`, `+.5` and `1e3`
- **THEN** the results are equal to the decimals of `-12.5`, `0.5` and `1000`

#### Scenario: Text with no digit after the decimal point
- **WHEN** a caller parses the text `1.`, `1.e2` and `-.5`
- **THEN** the results are equal to the decimals of `1`, `100` and `-0.5`

#### Scenario: Text that is not a number is refused
- **WHEN** a caller parses the text `abc`, the empty text, `.`, `+`, `1e` or `1.2.3`
- **THEN** the module raises the invalid-decimal error, and the error holds the text

#### Scenario: Exponent above the limit is refused
- **WHEN** a caller parses the text `1e32768` and the text `1e32769`
- **THEN** the module gives a decimal for the first text and raises the invalid-decimal error for the second text

### Requirement: Canonical decimal text
The numerics module SHALL write each decimal as one canonical text, which is the same for each two equal decimals. WHEN the parser accepts the canonical text of a decimal, the numerics module SHALL read that text back to an equal decimal.

#### Scenario: Canonical text has no digits without a value
- **WHEN** the module writes the decimals of the text `-12.50`, `+.5` and `1e3`
- **THEN** the canonical text is `-12.5`, `0.5` and `1000`

#### Scenario: Very small and very large values use an exponent
- **WHEN** the module writes the decimals of the text `0.0000001`, `1e-8`, `1e20` and `1e21`
- **THEN** the canonical text is `0.0000001`, `1e-8`, `100000000000000000000` and `1e+21`

#### Scenario: Canonical text reads back
- **WHEN** the module writes the quotient of the decimals of `287` and `3` as text and parses the text
- **THEN** the result is equal to the quotient

#### Scenario: A product above the limit of the parser
- **WHEN** a caller multiplies the decimal of `1e20000` by itself and parses the canonical text of the product, which is `1e+40000`
- **THEN** the parser raises the invalid-decimal error

#### Scenario: Text that the parser accepts can have canonical text that the parser refuses
- **WHEN** a caller parses the text `12345e32768` and then parses the canonical text of the result, which is `1.2345e+32772`
- **THEN** the first parse gives a decimal, and the second parse raises the invalid-decimal error

### Requirement: Plain notation
The numerics module SHALL write each decimal in plain notation, which has an optional minus sign, digits and an optional fraction, and has no exponent, or SHALL raise the digit-limit error. WHEN a caller parses the plain notation of a decimal, the numerics module SHALL give an equal decimal. WHILE the power of ten of a decimal is from -7 through 20, and the plain notation does not raise, the numerics module SHALL give the same text for the plain notation and for the canonical text.

#### Scenario: Plain notation has no exponent
- **WHEN** the module writes the decimals of the text `1e21`, `1e-8` and `-1e-8` in plain notation
- **THEN** the text is `1000000000000000000000`, `0.00000001` and `-0.00000001`

#### Scenario: Plain notation has no digits without a value
- **WHEN** the module writes the decimals of the text `-12.50`, `+.5`, `1e3` and `0.0` in plain notation
- **THEN** the text is `-12.5`, `0.5`, `1000` and `0`

#### Scenario: Plain notation reads back where the canonical text does not
- **WHEN** a caller parses the text `12345e32768`, writes the result in plain notation and parses that text
- **THEN** the plain notation has 32773 digits and no other character, and the last parse gives a decimal that is equal to the first result

#### Scenario: A value with at most six decimal places has one text
- **WHEN** the module writes the decimals of the text `0.000001`, `95.67` and `100` in plain notation and as canonical text
- **THEN** the two texts of each decimal are equal: `0.000001`, `95.67` and `100`

#### Scenario: Plain notation with too many digits
- **WHEN** a caller writes the fourteenth square of `1e32768` in plain notation
- **THEN** the module raises `TooManyDigits` with the number 536870913, and makes no text

### Requirement: Exact arithmetic
WHILE the power of ten of each operand and of the exact result has a magnitude of at most 1000000000, the numerics module SHALL give the exact result for the addition, the subtraction and the multiplication of two decimals, or SHALL raise the digit-limit error.

#### Scenario: A difference and a product are exact
- **WHEN** a caller subtracts the decimal of `2.75` from the decimal of `1.5`, and multiplies the decimal of `9007199254740993` by itself
- **THEN** the results are the decimals of `-1.25` and `81129638414606699710187514626049`

### Requirement: Division
WHEN a caller divides a decimal by a decimal that is not zero, and the power of ten of each operand and of the result has a magnitude of at most 1000000000, the numerics module SHALL give the exact quotient when it has a finite number of digits, else the quotient rounded to at least 50 significant digits with a tie away from zero, or SHALL raise the digit-limit error. IF the divisor is zero, THEN the numerics module SHALL raise a typed division-by-zero error.

#### Scenario: A quotient with a finite number of digits is exact
- **WHEN** a caller divides the decimal of `1` by the decimal of `4`
- **THEN** the result is the decimal of `0.25`

#### Scenario: A quotient without an end is rounded
- **WHEN** a caller divides the decimal of `287` by the decimal of `3`
- **THEN** the canonical text of the result starts with `95.` and has only the digit `6` after it, except the last digit, which is `7`, and it has at least 50 significant digits

#### Scenario: Division by zero
- **WHEN** a caller divides the decimal of `1` by the decimal of `0`
- **THEN** the module raises the division-by-zero error

### Requirement: Division rounded to decimal places
WHEN a caller divides a decimal by a decimal that is not zero and gives a number of decimal places, the numerics module SHALL give the multiple of ten to the power of minus that number that is nearest to the exact quotient, with a tie away from zero, or SHALL raise the digit-limit error. IF the divisor is zero, THEN the numerics module SHALL raise the typed division-by-zero error.

#### Scenario: A mean of three scores
- **WHEN** a caller divides the decimal of `287` by the decimal of `3` with 2 places
- **THEN** the result is the decimal of `95.67`

#### Scenario: A quotient just below a tie is not rounded two times
- **WHEN** a caller adds thirty decimals of `90` and the decimal of `89.845` minus `1e-60`, and divides the sum by the decimal of `31` with 2 places
- **THEN** the result is the decimal of `89.99`

#### Scenario: A tie rounds away from zero
- **WHEN** a caller divides the decimals of `1` and `-1` by the decimal of `8` with 2 places, and the decimals of `7` and `-7` by the decimal of `2` with 0 places
- **THEN** the results are `0.13`, `-0.13`, `4` and `-4`

#### Scenario: An exact quotient with fewer places
- **WHEN** a caller divides the decimal of `1` by the decimal of `4` with 5 places
- **THEN** the result is equal to the decimal of `0.25`

#### Scenario: A negative number of places
- **WHEN** a caller divides the decimals of `12345` and `1250` by the decimal of `1` with -2 places
- **THEN** the results are `12300` and `1300`

#### Scenario: The result can be greater than the dividend of a division by one
- **WHEN** a caller divides the decimal of `97.045` by the decimal of `1` with 2 places
- **THEN** the result is `97.05`, which is equal to the decimal of `97.045` rounded to 2 places

#### Scenario: An exact quotient with a very large number of places
- **WHEN** a caller divides the decimal of `1` by the decimal of `4` with 2147483647 places
- **THEN** the result is the decimal of `0.25`, and the module raises no error

#### Scenario: A quotient without an end with too many places
- **WHEN** a caller divides the decimal of `1` by the decimal of `3` with 10000000 places
- **THEN** the module raises `TooManyDigits`

#### Scenario: Division by zero with places
- **WHEN** a caller divides the decimal of `1` by the decimal of `0` with 2 places
- **THEN** the module raises the division-by-zero error

### Requirement: Remainder of whole numbers
WHEN a caller asks for the remainder of two decimals that are whole numbers, and the divisor is not zero, the numerics module SHALL give the remainder as a whole-number decimal, or SHALL raise the digit-limit error. IF the divisor is zero, THEN the numerics module SHALL raise the typed division-by-zero error. IF the divisor is not zero and one of the two decimals has a fraction, THEN the numerics module SHALL raise a typed error for a remainder that is not of whole numbers.

#### Scenario: Remainder of two whole numbers
- **WHEN** a caller asks for the remainder of the decimal of `7` and the decimal of `3`
- **THEN** the result is the decimal of `1`

#### Scenario: Remainder with a fraction is refused
- **WHEN** a caller asks for the remainder of the decimal of `7.5` and the decimal of `2`, and of the decimal of `7` and the decimal of `2.5`
- **THEN** the module raises the error for a remainder that is not of whole numbers for each of the two

#### Scenario: A zero divisor comes before a fraction
- **WHEN** a caller asks for the remainder of the decimal of `7.5` and the decimal of `0`
- **THEN** the module raises the division-by-zero error

### Requirement: Order of decimals
WHILE the power of ten of each of two decimals has a magnitude of at most 1000000000, the numerics module SHALL order the two decimals by their numeric value. The numerics module SHALL report two decimals as equal in this order only for two decimals that are equal.

#### Scenario: Order by value and not by text
- **WHEN** a caller sorts the decimals of the text `10`, `9.5`, `-3` and `1e1`
- **THEN** the order is `-3`, `9.5`, and then the two equal decimals of `10` and `1e1`

### Requirement: Rounding to decimal places
WHEN a caller rounds a decimal to a number of decimal places, the numerics module SHALL give the nearest multiple of ten to the power of minus that number, and SHALL round a tie away from zero. The numerics module SHALL accept each 32-bit whole number of places, also a negative number, and SHALL use zero places for a call that gives no number.

#### Scenario: An exact value rounds to two places
- **WHEN** a caller rounds the decimals of `97.125` and `97.124` to 2 places
- **THEN** the results are the decimals of `97.13` and `97.12`

#### Scenario: A tie rounds away from zero
- **WHEN** a caller rounds the decimals of `2.345` and `-2.345` to 2 places, and the decimals of `2.5` and `-2.5` with no number of places
- **THEN** the results are `2.35`, `-2.35`, `3` and `-3`

#### Scenario: More places than the decimal has
- **WHEN** a caller rounds the decimal of `2.5` to 5 places
- **THEN** the result is equal to the decimal of `2.5`

#### Scenario: A negative number of places rounds to tens and hundreds
- **WHEN** a caller rounds the decimals of `1250`, `1249` and `49` to -2 places
- **THEN** the results are `1300`, `1200` and `0`

#### Scenario: The largest and the smallest number of places
- **WHEN** a caller rounds the decimal of `7.5` to 2147483647 places and the decimal of `7` to -2147483648 places
- **THEN** the results are `7.5` and `0`, and the module raises no error

### Requirement: Truncation to decimal places
WHEN a caller truncates a decimal to a number of decimal places, the numerics module SHALL give the multiple of ten to the power of minus that number that is nearest to the decimal and not larger in magnitude. The numerics module SHALL accept each 32-bit whole number of places, also a negative number, and SHALL use zero places for a call that gives no number.

#### Scenario: Truncation never increases the magnitude
- **WHEN** a caller truncates the decimals of `95.669` and `-95.669` to 1 place, and the decimal of `99.999` to 2 places
- **THEN** the results are `95.6`, `-95.6` and `99.99`

#### Scenario: Truncation with no number of places gives a whole number
- **WHEN** a caller truncates the decimal of `95.669` with no number of places
- **THEN** the result is the decimal of `95`

#### Scenario: Truncation to hundreds
- **WHEN** a caller truncates the decimal of `1299` to -2 places
- **THEN** the result is the decimal of `1200`

### Requirement: Floor and ceiling
The numerics module SHALL give the floor of a decimal as the largest whole-number decimal that is not more than the decimal. The numerics module SHALL give the ceiling of a decimal as the smallest whole-number decimal that is not less than the decimal.

#### Scenario: Floor and ceiling of a negative value
- **WHEN** a caller asks for the floor and the ceiling of the decimal of `-1.5`
- **THEN** the floor is `-2` and the ceiling is `-1`

### Requirement: Conversion from machine numbers
The numerics module SHALL make an exact decimal from a 32-bit integer and from a 64-bit integer. WHEN a caller makes a decimal from a whole number of any size, the numerics module SHALL give the exact decimal, or SHALL raise the digit-limit error. IF a caller makes a decimal from a floating-point value that is not finite, THEN the numerics module SHALL raise a typed error.

#### Scenario: Whole numbers convert exactly
- **WHEN** a caller makes decimals from the 64-bit integer `-9223372036854775808` and from the whole number `123456789012345678901234567890`
- **THEN** the canonical texts are `-9223372036854775808` and `123456789012345678901234567890`

#### Scenario: A floating-point value that is not a number
- **WHEN** a caller makes a decimal from the floating-point value NaN or from an infinity
- **THEN** the module raises the error for a floating-point value that is not finite

### Requirement: Conversion to machine numbers
WHEN a caller asks for a decimal as a 32-bit integer or as a 64-bit integer, the numerics module SHALL give the integer for a whole-number decimal in the range of that kind, and no value for each other decimal. WHEN a caller asks for a decimal as a whole number of any size, the numerics module SHALL give the whole number for a whole-number decimal, or SHALL raise the digit-limit error, and SHALL give no value for a decimal with a fraction.

#### Scenario: A whole number converts and a fraction does not
- **WHEN** a caller asks for the decimals of `42` and `42.5` as 32-bit integers
- **THEN** the module gives `42` for the first decimal and no value for the second decimal

#### Scenario: A value outside the range gives no integer
- **WHEN** a caller asks for the decimal of `2147483648` as a 32-bit integer and as a 64-bit integer
- **THEN** the module gives no value for the 32-bit integer and `2147483648` for the 64-bit integer

#### Scenario: Two values with the same number of digits
- **WHEN** a caller asks for the decimals of `2147483647` and `2147483648` as 32-bit integers
- **THEN** the module gives `2147483647` for the first decimal and no value for the second decimal

### Requirement: JSON form of a decimal
WHEN the numerics module writes a decimal as JSON, the numerics module SHALL write a JSON string that holds the canonical text of the decimal. WHEN the numerics module reads a JSON string that holds text that the decimal parser accepts, the numerics module SHALL give the decimal of that text. IF the JSON value is not a string, or the parser refuses its text, THEN the numerics module SHALL fail with a decode error that names the JSON path of the value.

#### Scenario: A decimal becomes a JSON string
- **WHEN** the module writes the decimal of `95.67` as JSON
- **THEN** the JSON is the string `"95.67"`

#### Scenario: A value with at most six decimal places has no exponent in JSON
- **WHEN** the module writes the decimals of `0.000001`, `0.5` and `100` as JSON
- **THEN** the JSON is the strings `"0.000001"`, `"0.5"` and `"100"`, which are the plain notation of the three decimals

#### Scenario: The JSON form reads back to an equal decimal
- **WHEN** the module writes the decimal of `287` divided by `3` as JSON and reads the JSON back
- **THEN** the result is equal to the decimal that the module wrote

#### Scenario: Text that is not canonical is accepted
- **WHEN** the module reads the JSON strings `"0.50"` and `"0.00000001"`
- **THEN** the results are the decimals of `0.5` and `1e-8`

#### Scenario: A JSON number is refused
- **WHEN** the module reads the JSON number `0.5` in the field `score` of an object
- **THEN** the read fails with a decode error whose path names the field `score`

#### Scenario: A JSON string that is not a decimal is refused
- **WHEN** the module reads the JSON string `"abc"`
- **THEN** the read fails with a decode error

#### Scenario: The reader refuses an exponent above the limit, also in text that the module wrote
- **WHEN** a caller parses the text `0.`, then 32768 zeros, then `1`, writes the result as JSON, and reads the JSON back
- **THEN** the JSON is the string `"1e-32769"`, and the read fails with a decode error

### Requirement: Generator for property tests
The numerics module SHALL give a generator and a shrinker of decimals that a property test can use for an input of the decimal type. The numerics module SHALL give from the generator and from the shrinker only decimals in the canonical form whose canonical text the parser accepts.

#### Scenario: A law takes a decimal as its input
- **WHEN** a law suite runs a property with one decimal as its input
- **THEN** the property runs with generated decimals, and a failure reports a shrunk decimal

#### Scenario: Generated decimals read back from their text
- **WHEN** a property writes each generated decimal and each shrunk decimal as text and parses the text
- **THEN** each result is equal to its decimal

### Requirement: Pure numerics module on four targets
The `moonrockz/numerics` module SHALL do no I/O and SHALL depend on no module outside the MoonBit core library. The `moonrockz/numerics` module SHALL pass its unit tests and its property laws on `wasm`, `wasm-gc`, `js` and `native`. The `moonrockz/numerics` module SHALL be in the publish list of the release before each published module that imports it.

#### Scenario: Four targets
- **WHEN** `moon test` runs the tests of `pkgs/numerics` and of `tests/numerics-laws` on `wasm`, `wasm-gc`, `js` and `native`
- **THEN** each test passes on each target

#### Scenario: Publish order
- **WHEN** the script tests of the release compare the publish list with the imports of each module
- **THEN** `moonrockz/numerics` comes before `moonrockz/rego` and before each other module that imports it, and the two copies of the list are equal
