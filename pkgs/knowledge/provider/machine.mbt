///|
/// How the store paths of a store of the whole machine name its files.
#derive(Eq, Debug)
pub(all) enum MachineLayout {
  /// Linux and macOS: a store path is the names below `/`.
  RootSlash
  /// Windows: the first name of a store path is a drive, such as `C:`, and the
  /// other names are below the root of that drive.
  WindowsDrives
}

///|
/// The volume of a store path of the machine.
#derive(Eq, Debug)
pub(all) enum MachineVolume {
  /// The root `/` of Linux and macOS.
  Root
  /// A drive of Windows. The letter is in upper case.
  Drive(Char)
}

///|
/// The volume of the store path with these segments, and the segments below
/// the volume. `None` when the layout has drives and the first segment is not
/// a drive.
pub fn MachineLayout::split(
  self : MachineLayout,
  segments : ArrayView[String],
) -> (MachineVolume, ArrayView[String])? {
  match self {
    RootSlash => Some((Root, segments))
    WindowsDrives =>
      match segments {
        [first, .. rest] =>
          match first {
            [letter, ':'] if letter is ('a'..<='z' | 'A'..<='Z') =>
              Some((Drive(letter.to_ascii_uppercase()), rest))
            _ => None
          }
        [] => None
      }
  }
}

///|
/// The first segment of a store path on the volume: `C:` for a drive, and
/// `None` for the root `/`, which has no segment.
pub fn MachineVolume::segment(self : MachineVolume) -> String? {
  match self {
    Root => None
    Drive(letter) => Some("\{letter}:")
  }
}

///|
pub extend MachineLayout with Eq::{not_equal, equal}

///|
pub extend MachineLayout with @debug.Debug::{to_repr}

///|
pub extend MachineVolume with Eq::{not_equal, equal}

///|
pub extend MachineVolume with @debug.Debug::{to_repr}
