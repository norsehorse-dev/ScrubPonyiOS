# Core + shim verification

Before wrapping the core in Swift, `sp_scrub.c` plus the vendored `core/` were
compiled with clang and run over the desktop synthetic fixtures to prove the
bridge is correct. This is the evidence behind the parity test's golden values.

Build (Linux; on Darwin the POSIX feature macro is unnecessary):

```
clang -std=c11 -D_GNU_SOURCE -Wall -Wextra -O2 -I include -I . core/*.c sp_scrub.c driver.c -o spdriver
```

Compiled clean, no warnings. Results under the default policy (keep
orientation, non-strict):

    fixture                  fmt   drop keep gps orMatters orKept  in    -> out
    clean_no_metadata.jpg    JPEG   0    9    0    0        0      4491     4491
    cmyk_adobe.jpg           JPEG   0    7    0    0        0      9882     9882
    ducky_app12.jpg          JPEG   2   10    0    0        0      4563     4509
    fill_padding.jpg         JPEG   0   10    0    0        0      4513     4509
    iptc_comment.jpg         JPEG   2   10    0    0        0      4665     4509
    kitchen_sink.jpg         JPEG   5   11    1    1        1     10059     5151
    mirrored_rot270.jpg      JPEG   1   10    0    1        1      4782     4718
    mpf_app2.jpg             JPEG   1   10    0    0        0      4541     4509
    phone_gps.jpg            JPEG   1   10    1    0        0      7213     5019
    portrait_rot90.jpg       JPEG   1   10    1    1        1      6644     4718
    progressive.jpg          JPEG   1    8    0    0        0      3341     3318
    restart_markers.jpg      JPEG   0   11    0    0        0      4525     4525
    xmp_icc.jpg              JPEG   1   11    0    0        0      8461     5115
    png_metadata.png         PNG    1    4    1    1        1      2161      235
    webp_metadata.webp       WebP   2    3    1    1        1      2178      186
    heic_metadata.heic       HEIC   2    1    1    1        1      2616      455

Checks that passed:

- All four formats detected and scrubbed; zero hard failures.
- GPS-bearing fixtures reported `gps=1`; re-scrubbing a clean copy reported
  `gps=0` and dropped nothing (idempotent).
- Output never larger than input.
- Originals byte-for-byte unchanged after scrubbing.
- `--strict --no-orientation` dropped more segments and did not re-emit the
  orientation block (`orKept=0`).

## Caveat: real iPhone HEIC

The only HEIC fixture is a 2.6 KB synthetic file and it scrubs fine, but real
iPhone camera HEICs are often grid/tiled (multiple image items) and may carry
extra boxes. Whether the core rewrites those or returns `SP_ERR_UNSUPPORTED` is
not settled by this fixture. Run `sp_scrub` over a batch of actual iPhone photos
early — if coverage is poor, that is shared-core work in the ScrubPony repo, not
iOS glue.
