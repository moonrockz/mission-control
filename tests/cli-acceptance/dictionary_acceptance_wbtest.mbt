///|
let dictionary_features : Array[String] = [
  "cli-acceptance/features/dictionary-read.feature", "cli-acceptance/features/dictionary-write.feature",
  "cli-acceptance/features/dictionary-files.feature", "cli-acceptance/features/dictionary-audit.feature",
]

///|
fn dictionary_options() -> @moonspec.RunOptions {
  @moonspec.RunOptions::RunOptions(
    dictionary_features.map(f => @moonspec.FeatureSource::File(f)),
  )
}

///|
async test "dictionary acceptance scenarios" {
  // Pass 1 records the script of each command; the async test runs the
  // scripts; pass 2 checks.
  dictionary_phase.val = Record
  @moonspec.run_or_fail(
    () => DictionaryWorld::DictionaryWorld(),
    dictionary_options(),
  )
  assert_true(dictionary_scripts.length() > 0)
  run_dictionary_scripts()
  dictionary_phase.val = Check
  @moonspec.run_or_fail(
    () => DictionaryWorld::DictionaryWorld(),
    dictionary_options(),
  )
}
