# Handoff: implementation evidence (T1, T3)

Date: 2026-11-25. Branch: `fix/navidrome-playlists-path`.

## What the first attempt got wrong

PR #906 mounted the `.nsp` ConfigMap at a top-level `/playlists` and set
`PlaylistsPath = "/playlists"`. Both assumptions were false:

1. **`PlaylistsPath` is not a directory.** It is a list of Ant-style globs
   evaluated against `MusicFolder`; the default is `.:**`. `conf/configuration.go`
   validates it with `doublestar.Match(path, "")`, which only makes sense for
   globs. An absolute path therefore matches nothing inside the library.
2. **It fails silently.** No warning, no error, no playlist log line. A full
   scan completed in 304 ms and the `playlist` table stayed empty.
3. **Nesting was never the problem.** The PR #889 CrashLoop was
   `mkdirat /music/playlists: read-only file system`: kubelet had to *create*
   the mountpoint inside the read-only subPath. Pre-creating the directory
   removes the failure.

`AutoImportPlaylists` was ruled out as a cause by experiment: it is `true` by
default, and removing the explicit env var left the three playlists imported.

## Live experiment (reversible, on the single-writer cluster)

    # 1. pre-create the mountpoint in PVC content, owner 568
    kubectl -n media exec lidarr-... -- sh -c \
      'mkdir -p /data/media/music/playlists && chown 568:568 /data/media/music/playlists'

    # 2. nested ConfigMap mount inside MusicFolder + relative glob
    #    volumes: nsp-nested -> configMap navidrome-pansofia-playlists
    #    mountPath: /music/playlists (readOnly)
    #    ND_PLAYLISTSPATH=playlists

    # 3. inside the pod
    ls -1 /music/playlists
    # baroque.nsp  classicism.nsp  romanticism.nsp

    sqlite3 -header /data/navidrome.db "select id,name,public from playlist;"
    # id|name|public
    # 2lzLAJBFkjFBjBNMZu6Hwl|Pansofia - Baroque|1
    # 2AVjPmUjD03fohPX0g97v6|Pansofia - Classicism|1
    # 6XfiemtDy7Rd61mTDy2cgO|Pansofia - Romanticism|1

No full scan was required: the startup scan imported them.

## Result

`T1` and `T3` verified by effect: three `.nsp` files on disk became three
public smart playlists in the database, with `PlaylistsPath = "playlists"` and
the mount at `/music/playlists`.
