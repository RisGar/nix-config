{
  lib,
  pkgs,
}:

# nixpkgs wraps many GUI apps' main executable in a trampoline that `exec`s a
# hidden binary (`.Foo-wrapped`). macOS 27 attributes a window through the bundle
# of the *launched* executable, so trampolined apps end up with `pid == -1` (or
# missing from `NSWorkspace.runningApplications`) and AeroSpace never sees them.
#
# This rebuilds the bundle in a layout macOS accepts: the main executable becomes
# a symlink to the real binary, the rest of the bundle is symlinked in place, and
# whatever the trampoline exported moves into `Info.plist`'s `LSEnvironment`. A
# package whose trampoline passes arguments (`--add-flags`) is refused: argv
# cannot be reproduced that way.
#
# See nixpkgs PR #249268 (`writeDarwinBundle` moved off shell wrappers for the
# same reason).
{
  # Package providing the bundle to fix.
  src,
  # Bundle directory name inside `src/Applications`, e.g. "Logseq.app".
  app,
  # Store path of the binary that must become the main executable.
  executable,
  # Environment the trampoline exported. macOS sets these variables, so a
  # variable the session already defines (e.g. PATH) needs a complete value.
  env ? { },
  # Directories to ship inside `lib`, e.g. "mozilla/native-messaging-hosts", so
  # consumers can add entries below them (see the `lib` handling below).
  libDirs ? [ ],
}:

let
  name = lib.removeSuffix ".app" app;
  srcApp = "${src}/Applications/${app}";
  envFile = pkgs.writeText "lsenvironment-${name}.json" (builtins.toJSON env);
in
pkgs.runCommandLocal "macos-app-fix-${name}"
  {
    nativeBuildInputs = [ pkgs.python3 ];
    meta = src.meta or { };
  }
  ''
        set -euo pipefail

        srcApp=${lib.escapeShellArg srcApp}
        srcPkg=${lib.escapeShellArg "${src}"}
        realBinary=${lib.escapeShellArg executable}
        bundle="$out/Applications/${app}"
        mirrorLib=${if libDirs == [ ] then "false" else "true"}

        # Mirrors a tree with real directories and symlinked leaves, so entries can
        # still be added below it.
        mirrorDirs() {
          mkdir -p "$2"
          local entry
          for entry in "$1"/*; do
            [ -e "$entry" ] || [ -L "$entry" ] || continue
            if [ -d "$entry" ]; then
              mirrorDirs "$entry" "$2/$(basename "$entry")"
            else
              ln -s "$entry" "$2/$(basename "$entry")"
            fi
          done
        }

        test -e "$realBinary" || {
          echo "error: ${name}: main executable $realBinary does not exist" >&2
          exit 1
        }

        # Adds LSEnvironment to Info.plist and reports the declared executable.
        mkdir -p "$bundle/Contents/MacOS"
        mainExecutable=$(
          python3 ${./macos-app-fix-plist.py} \
            "$srcApp/Contents/Info.plist" "$bundle/Contents/Info.plist" ${envFile}
        )

        trampoline="$srcApp/Contents/MacOS/$mainExecutable"
        if [ "$(readlink -f "$realBinary")" = "$(readlink -f "$trampoline")" ]; then
          echo "error: ${name}: 'executable' is the trampoline itself ($mainExecutable); nothing would change" >&2
          exit 1
        fi
        if [ -f "$trampoline" ] && grep -qa -- '--add-flags' "$trampoline"; then
          echo "error: ${name}: the trampoline passes arguments to the real binary, which" >&2
          echo "       LSEnvironment cannot reproduce; this package needs a different fix" >&2
          exit 1
        fi

        # Mirror the package's other outputs (bin, share, further bundles, …) so the
        # result stays a drop-in replacement for `src`.
        mkdir -p "$out/Applications"
        for entry in "$srcPkg"/*; do
          [ -e "$entry" ] || [ -L "$entry" ] || continue
          base=$(basename "$entry")
          if [ "$base" = Applications ]; then
            for other in "$entry"/*; do
              [ -e "$other" ] || [ -L "$other" ] || continue
              otherBase=$(basename "$other")
              [ "$otherBase" = "${app}" ] && continue
              ln -s "$other" "$out/Applications/$otherBase"
            done
          elif [ "$mirrorLib" = true ] && [ "$base" = lib ]; then
            # `lib` holds extension points other packages add to (native messaging
            # hosts, PKCS#11 modules). A symlink into the store cannot be extended,
            # which is what made home-manager's `mkdir -p` on it fail.
            mirrorDirs "$entry" "$out/lib"
          else
            ln -s "$entry" "$out/$base"
          fi
        done

        # Pre-create the extension points (see `libDirs`) so consumers' `mkdir -p` on
        # them is a no-op instead of a write.
    ${lib.concatMapStrings (dir: ''
      mkdir -p "$out"/${lib.escapeShellArg "lib/${dir}"}
    '') libDirs}

        # Everything else in the bundle is symlinked, so relative lookups still work.
        for entry in "$srcApp"/Contents/*; do
          [ -e "$entry" ] || [ -L "$entry" ] || continue
          base=$(basename "$entry")
          case "$base" in
            MacOS | Info.plist) continue ;;
          esac
          ln -s "$entry" "$bundle/Contents/$base"
        done

        # Contents/MacOS is rebuilt too: the real binary is often a hidden sibling of
        # the trampoline, and some launchers resolve helpers relative to it.
        shopt -s dotglob nullglob
        for entry in "$srcApp"/Contents/MacOS/*; do
          ln -s "$entry" "$bundle/Contents/MacOS/$(basename "$entry")"
        done
        shopt -u dotglob nullglob

        # The fix: a symlink, so `proc_pidpath` maps back to this bundle.
        ln -sfn "$realBinary" "$bundle/Contents/MacOS/$mainExecutable"

        echo "fixed ${name}: $mainExecutable -> $realBinary"
  ''
