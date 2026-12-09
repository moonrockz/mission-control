// Laws of the structure provider of an extension and of the structure plan.

///|
/// A call port that answers each call with one reply.
priv struct ReplyPort {
  reply : Bytes
}

///|
impl @extension.ExtensionPort for ReplyPort with fn call(
  self,
  _export,
  _request,
) {
  self.reply
}

///|
impl @extension.ExtensionPort for ReplyPort with fn stop_reason(_self) {
  None
}

///|
/// The names, the media types and the file extensions of the generated
/// declarations. The lists are short, and they have the media type and a file
/// extension of Markdown, so that many generated lists have a declaration that
/// the plan refuses.
let plan_names : ReadOnlyArray[String] = [
  "alpha-notes", "b", "team-notes", "zz-9", "notes", "team",
]

///|
let plan_media_types : ReadOnlyArray[String] = [
  "text/x-team-notes", "text/x-alpha-notes", "text/markdown", "application/x-deck",
]

///|
let plan_file_extensions : ReadOnlyArray[String] = [
  "tnote", "anote", "md", "deck", "markdown", "n2",
]

///|
/// The paths of the laws. They have each file extension of the declarations
/// in lower case and in upper case, a file extension that no declaration
/// names, and names without a file extension that a declaration can name.
let plan_paths : ReadOnlyArray[String] = [
  "docs/guide.md", "docs/GUIDE.MD", "notes/a.markdown", "releases/1.4.tnote", "releases/1.4.TNOTE",
  "notes/a.anote", "slides/q3.deck", "slides/Q3.Deck", "notes/a.n2", "data/table.csv",
  "Makefile", "notes/.tnote", "notes/a.tnöte", "notes/tnote",
]

///|
/// From 0 to 4 structure declarations with different names. A declaration has
/// from 1 to 3 file extensions.
fn gen_declarations(seed : UInt32) -> Array[@extension.StructureDeclaration] {
  let count = pick(seed, 5)
  let names = permute(plan_names[:], seed >> 3)
  let declarations = []
  for index in 0..<count {
    let name = @extension.ExtensionName(names[index]) catch {
      _ => abort("valid test extension name")
    }
    let media_type = @view.MediaType(
      plan_media_types[pick(
        seed >> ((index * 5 + 2) % 24),
        plan_media_types.length(),
      )],
    ) catch {
      _ => abort("valid test media type")
    }
    let file_extensions = []
    for position in 0..<(pick(seed >> ((index * 3 + 7) % 24), 3) + 1) {
      let text = plan_file_extensions[pick(
          seed >> ((index * 7 + position * 4 + 1) % 24),
          plan_file_extensions.length(),
        )]
      file_extensions.push(
        @extension.FileExtension(text) catch {
          _ => abort("valid test file extension")
        },
      )
    }
    declarations.push(
      @extension.StructureDeclaration(name, media_type, file_extensions[:]) catch {
        _ => abort("a declaration with a file extension is valid")
      },
    )
  }
  declarations
}

///|
/// The declaration whose provider `provider` is: the one with its media type
/// and its file extensions. Two declarations can be equal but for their
/// names, and the plan then registers the one with the earlier name.
fn declaration_of(
  declarations : Array[@extension.StructureDeclaration],
  provider : &@view.StructureProvider,
) -> @extension.ExtensionName? {
  let extensions = provider.extensions()
  let mut found : @extension.ExtensionName? = None
  for declaration in declarations {
    if declaration.media_type == provider.media_type() &&
      declaration.file_extensions.map(e => e.as_str()) == extensions {
      found = match found {
        Some(earlier) if earlier.compare(declaration.name) <= 0 => Some(earlier)
        _ => Some(declaration.name)
      }
    }
  }
  found
}

///|
test "law: the provider of an extension gives an equal outline for each reply that the writer writes" {
  @expect.for_all(
    (seed : UInt32) => {
      let (text, outline) = gen_reply_outline(seed)
      let name = @extension.ExtensionName(gen_extension_name(seed)) catch {
        _ => abort("generated extension name is valid by construction")
      }
      let media_type = @view.MediaType("text/x-team-notes") catch {
        _ => abort("valid test media type")
      }
      let file_extension = @extension.FileExtension("tnote") catch {
        _ => abort("valid test file extension")
      }
      let declaration = @extension.StructureDeclaration(name, media_type, [
        file_extension,
      ]) catch {
        _ => abort("a declaration with a file extension is valid")
      }
      let port = ReplyPort::{ reply: @extension.outline_reply(outline), }
      let questions = Ref(0)
      let set = @extension.ExtensionSet(asked => {
        questions.val += 1
        if asked == name {
          Some(Loaded(port))
        } else {
          None
        }
      })
      let provider : &@view.StructureProvider = @extension.ExtensionStructureProvider(
        declaration, set,
      )
      let first = provider.outline(text) catch {
        _ => abort("the provider refused a reply of the writer")
      }
      let second = provider.outline(text) catch {
        _ => abort("the provider refused a reply of the writer")
      }
      @expect.expect_all(s => {
        s.expect(first).to_equal(outline)
        s.expect(second).to_equal(outline)
        // The set keeps its first answer for a name.
        s.expect(questions.val).to_equal(1)
      })
    },
    seed=0xe106_0101UL,
    count=128U,
    max_size=32U,
  )
}

///|
test "law: the registry of a plan gives the Markdown provider for each path that the default registry gives it for" {
  @expect.for_all(
    (seed : UInt32) => {
      let declarations = gen_declarations(seed)
      let built_in = @markdown.default_registry()
      let plan = @extension.StructurePlan::new(built_in, declarations[:])
      let registry = plan.registry(@extension.ExtensionSet::empty())
      @expect.expect_all(s => {
        for text in plan_paths {
          let path = workspace_path(text)
          guard built_in.provider_for_workspace_path(path) is Some(expected) else {
            continue
          }
          let found = registry.provider_for_workspace_path(path)
          s
          .expect(found.map(provider => provider.media_type()))
          .to_equal(Some(expected.media_type()))
          s
          .expect(found.map(provider => provider.extensions()))
          .to_equal(Some(expected.extensions()))
          // No extension and no refusal for a path of a built-in provider.
          s.expect(plan.extension_for(path)).to_equal(None)
          s.expect(plan.refusal_for(path)).to_equal(None)
        }
        // The same for the media type.
        s
        .expect(
          registry
          .provider_for_media_type(@view.MediaType::markdown())
          .map(provider => provider.extensions()),
        )
        .to_equal(Some(["md", "markdown"]))
      })
    },
    seed=0xe106_0102UL,
    count=256U,
    max_size=32U,
  )
}

///|
test "law: the registry of a plan gives the provider of an extension exactly when the plan gives that extension" {
  @expect.for_all(
    (seed : UInt32) => {
      let declarations = gen_declarations(seed)
      let built_in = @markdown.default_registry()
      let plan = @extension.StructurePlan::new(built_in, declarations[:])
      let questions = Ref(0)
      let registry = plan.registry(
        @extension.ExtensionSet(_ => {
          questions.val += 1
          None
        }),
      )
      // The order of the declarations does not change the plan.
      let other = @extension.StructurePlan::new(
        built_in,
        permute(declarations[:], seed >> 11)[:],
      )
      @expect.expect_all(s => {
        for text in plan_paths {
          let path = workspace_path(text)
          let of_registry = match registry.provider_for_workspace_path(path) {
            Some(provider) =>
              if built_in.provider_for_workspace_path(path) is Some(_) {
                None
              } else {
                declaration_of(declarations, provider)
              }
            None => None
          }
          s.expect(plan.extension_for(path)).to_equal(of_registry)
          // A path has an extension, a refusal or none of the two.
          if plan.extension_for(path) is Some(_) {
            s.expect(plan.refusal_for(path)).to_equal(None)
          }
          s.expect(other.extension_for(path)).to_equal(plan.extension_for(path))
          s.expect(other.refusal_for(path)).to_equal(plan.refusal_for(path))
        }
        s.expect(other.problems()).to_equal(plan.problems())
        // One problem for each declaration without a provider.
        // A declaration can name the media type and the file extensions of
        // the Markdown provider, and that provider is not its provider.
        let registered = declarations.filter(declaration => {
          built_in.provider_for_media_type(declaration.media_type) is None &&
          registry.provider_for_media_type(declaration.media_type)
          is Some(provider) &&
          declaration_of(declarations, provider) == Some(declaration.name)
        })
        s
        .expect(plan.problems().length() + registered.length())
        .to_equal(declarations.length())
        // The plan and its registry ask the set of extensions no question.
        s.expect(questions.val).to_equal(0)
      })
    },
    seed=0xe106_0103UL,
    count=512U,
    max_size=32U,
  )
}
