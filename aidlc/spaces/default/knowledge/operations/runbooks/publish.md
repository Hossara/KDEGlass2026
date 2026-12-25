# Publish a change

Users install from `main`, so a merge is a release. It needs the owner's approval.

## Without a change in `native/`

1. Run the [quick checks](../../aidlc-shared/testing.md) on the branch.
2. Open a pull request. After the approval, merge it.
3. Check that `main` has the commit, and write the [release record](../README.md).

## With a change in `native/`

1. Push the branch. The [Plugins workflow](../../../../../../.github/workflows/plugins.yml) runs for every branch: it builds for the four systems and adds the archives to the `plugins` release. Archives with another checksum stay, so users notice nothing.
2. Get the checksum of the branch:
   ```sh
   find native -type f -not -path '*/__pycache__/*' | LC_ALL=C sort | xargs sha256sum | sha256sum | cut -c1-12
   ```
3. List the archives with it. There have to be four, one for each system in [Product](../../aidlc-shared/product.md):
   ```sh
   gh api repos/Hossara/moshajar/releases/tags/plugins --jq '.assets[].name' | grep <checksum>
   ```
4. Fewer than four, or no answer: stop. After a merge, users of the missing system would have to compile.
5. Merge after the approval, and write the release record with commit and checksum.

The workflow also runs once a day and builds for new KWin versions of these systems.

## Go back

Make a branch, `git revert <commit>`, and take the same way to `main`. The archives of the older state are still in the release, so never delete them. Users then run:

```sh
git switch main && git pull && ./install.sh
```

A log out and in finishes it.

## A new KWin series

1. Get KWin's source and run `native/effect/port.py <source>`. It stops if KWin's code changed in a way it does not know; adapt `port.py` then.
2. Add the system to `.github/workflows/plugins.yml`, the README and [Product](../../aidlc-shared/product.md).

## Try other archives

The download address is `RELEASES` in `scripts/packages.sh`. For a test, set `GLASS_RELEASES` to another one.
