///|
priv struct ProductFileEdit {
  path : @core.AuthoringRelPath
  original : Bytes
  replacement : Bytes
}

///|
/// Check the exact bytes, including the original line endings. Treat a
/// missing file, a new symlink or a failed read as a conflict.
async fn matching_product_target(
  root : @core.FolderPath,
  path : @core.AuthoringRelPath,
  expected : Bytes,
) -> String? {
  guard verify_product_target_confined(root, path) is Ok((target, _)) else {
    return None
  }
  let file = @core.FolderPath(target, root.platform()) catch {
    _ => return None
  }
  if read_regular_file_bytes_capped(file, expected.length().to_int64()) ==
    Some(expected) {
    Some(target)
  } else {
    None
  }
}

///|
/// A retry after a sharing violation must also check the current bytes.
async fn undo_created_product_file(
  root : @core.FolderPath,
  path : @core.AuthoringRelPath,
  expected : Bytes,
) -> Unit {
  retry_in_use(() => {
    if matching_product_target(root, path, expected) is Some(target) {
      @fs.remove(target, allow_missing=true)
    }
  })
}

///|
/// New files use exclusive creation. Apply edits only after those writes
/// succeed and check the original index last, even for an existing link.
async fn apply_product_creation(
  root : @core.FolderPath,
  root_real : @core.FolderPath,
  files : Array[(@core.AuthoringRelPath, Bytes)],
  edits : Array[ProductFileEdit],
  index : @core.ProductIndexPlan,
) -> Result[Array[String], (@app.ProductMutationRefusalCode, String)] noraise {
  let written = []
  let mut complete = false
  defer (if !complete {
    @async.protect_from_cancel(() => {
      // Reverse only completed writes and never undo another writer's edit.
      for i = written.length() - 1; i >= 0; i = i - 1 {
        if i < files.length() {
          let (path, bytes) = files[i]
          undo_created_product_file(root, path, bytes) catch {
            _ => ()
          }
        } else {
          let edit = edits[i - files.length()]
          ignore(
            write_existing_product_file_atomic(
              root,
              edit.path,
              edit.original,
              expected=edit.replacement,
            ),
          )
        }
      }
    }) catch {
      _ => ()
    }
  })
  for file in files {
    let (path, bytes) = file
    match write_new_product_file_exclusive(root, path, root_real, bytes) {
      Ok(_) => written.push(path.as_str())
      Err(err) => return Err(err)
    }
  }
  for edit in edits {
    match
      write_existing_product_file_atomic(
        root,
        edit.path,
        edit.replacement,
        expected=edit.original,
      ) {
      Ok(_) => written.push(edit.path.as_str())
      Err(err) => return Err(err)
    }
  }
  if index is ExistingIndex(path, original~, replacement~) {
    let expected = @utf8.encode(original)
    match replacement {
      Some(text) =>
        match
          write_existing_product_file_atomic(
            root,
            path,
            @utf8.encode(text),
            expected~,
          ) {
          Ok(_) => written.push(path.as_str())
          Err(err) => return Err(err)
        }
      None => {
        let current = retry_in_use(() => {
          matching_product_target(root, path, expected)
        }) catch {
          _ => None
        }
        if current is None {
          return Err(
            (
              InvalidPath,
              "File '\{path.as_str()}' changed. Review the files again.",
            ),
          )
        }
      }
    }
  }
  complete = true
  Ok(written)
}
