///|
async test "SDD framework acceptance scenarios" {
  @moonspec.run_or_fail(
    () => SddWorld::SddWorld(),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File("sdd-acceptance/features/discovery.feature"),
      @moonspec.FeatureSource::File("sdd-acceptance/features/structure.feature"),
      @moonspec.FeatureSource::File("sdd-acceptance/features/ears.feature"),
      @moonspec.FeatureSource::File("sdd-acceptance/features/links.feature"),
      @moonspec.FeatureSource::File("sdd-acceptance/features/rules.feature"),
      @moonspec.FeatureSource::File(
        "sdd-acceptance/features/openspec-projection.feature",
      ),
      @moonspec.FeatureSource::File(
        "sdd-acceptance/features/superpowers-projection.feature",
      ),
    ]),
  )
}
