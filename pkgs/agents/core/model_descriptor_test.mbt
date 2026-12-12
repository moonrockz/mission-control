///|
test "ModelFamily and ModelVersion enforce smart constructor boundaries" {
  let fam = @core.ModelFamily("claude_4.6-sonnet")
  let ver = @core.ModelVersion("4.6-rc1")
  let fam_64 = "a".repeat(64)
  let fam_65 = "a".repeat(65)
  let ver_64 = "1".repeat(64)
  let ver_65 = "1".repeat(65)

  let ok_fam_64 = try {
    let _ = @core.ModelFamily(fam_64)
    true
  } catch {
    _ => false
  }
  let err_fam_65 = try {
    let _ = @core.ModelFamily(fam_65)
    false
  } catch {
    @core.TooLong(field="model_family", max_length=64, actual_length=65) => true
    _ => false
  }
  let err_fam_upper = try {
    let _ = @core.ModelFamily("Claude Sonnet")
    false
  } catch {
    @core.InvalidCharacter(field="model_family", ..) => true
    _ => false
  }
  let err_fam_empty = try {
    let _ = @core.ModelFamily("")
    false
  } catch {
    @core.Empty(field="model_family") => true
    _ => false
  }
  let ok_ver_64 = try {
    let _ = @core.ModelVersion(ver_64)
    true
  } catch {
    _ => false
  }
  let err_ver_65 = try {
    let _ = @core.ModelVersion(ver_65)
    false
  } catch {
    @core.TooLong(field="model_version", max_length=64, actual_length=65) =>
      true
    _ => false
  }
  let err_ver_ws = try {
    let _ = @core.ModelVersion(" 4.6 ")
    false
  } catch {
    @core.SurroundingWhitespace(field="model_version", ..) => true
    _ => false
  }
  let err_ver_ctrl = try {
    let _ = @core.ModelVersion("4.6\n")
    false
  } catch {
    @core.SurroundingWhitespace(..) | @core.ControlCharacter(..) => true
    _ => false
  }
  let err_ver_mid_ctrl = try {
    let _ = @core.ModelVersion("4.\u{0007}6")
    false
  } catch {
    @core.ControlCharacter(field="model_version", ..) => true
    _ => false
  }

  @expect.expect_all(s => {
    s.expect(fam.as_string()).to_equal("claude_4.6-sonnet")
    s.expect(ver.as_string()).to_equal("4.6-rc1")
    s.expect(ok_fam_64).to_equal(true)
    s.expect(err_fam_65).to_equal(true)
    s.expect(err_fam_upper).to_equal(true)
    s.expect(err_fam_empty).to_equal(true)
    s.expect(ok_ver_64).to_equal(true)
    s.expect(err_ver_65).to_equal(true)
    s.expect(err_ver_ws).to_equal(true)
    s.expect(err_ver_ctrl).to_equal(true)
    s.expect(err_ver_mid_ctrl).to_equal(true)
  })
}

///|
test "ModelDescriptor supports cataloged metadata, raw fallback, and versioned JSON round-trips" {
  let cataloged = @core.ModelDescriptor(
    provider=@core.ProviderId("claude"),
    family=@core.ModelFamily("claude"),
    version=@core.ModelVersion("4.6"),
    id=@core.ModelName("claude-sonnet-4.6"),
  )
  let raw = @core.ModelDescriptor::from_raw(
    provider=@core.ProviderId("custom-local"),
    id=@core.ModelName("my-finetuned-v1"),
  )

  let encoded_cataloged = @core.encode_model_descriptor_string(cataloged)
  let decoded_cataloged = @core.decode_model_descriptor_string(
    encoded_cataloged,
  )
  let encoded_raw = @core.encode_model_descriptor_string(raw)
  let decoded_raw = @core.decode_model_descriptor_string(encoded_raw)

  let bad_version = try {
    let _ = @core.decode_model_descriptor_string(
      "{\"schema_version\":2,\"provider\":\"claude\",\"id\":\"claude-sonnet-4.6\"}",
    )
    false
  } catch {
    @core.UnsupportedSchemaVersion(version=2) => true
    _ => false
  }

  @expect.expect_all(s => {
    s.expect(cataloged.provider().as_string()).to_equal("claude")
    s
    .expect(cataloged.family().map(f => f.as_string()))
    .to_equal(Some("claude"))
    s.expect(cataloged.version().map(v => v.as_string())).to_equal(Some("4.6"))
    s.expect(cataloged.id().as_string()).to_equal("claude-sonnet-4.6")
    s.expect(raw.provider().as_string()).to_equal("custom-local")
    s.expect(raw.family()).to_equal(None)
    s.expect(raw.version()).to_equal(None)
    s.expect(raw.id().as_string()).to_equal("my-finetuned-v1")
    s.expect(decoded_cataloged).to_equal(cataloged)
    s.expect(decoded_raw).to_equal(raw)
    s.expect(bad_version).to_equal(true)
  })
}
