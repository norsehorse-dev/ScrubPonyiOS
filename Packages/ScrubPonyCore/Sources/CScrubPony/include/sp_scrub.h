/* sp_scrub — the iOS bridge to the ScrubPony C core.
 *
 * This is the only surface the Swift side sees. It hides every core type
 * behind two plain-C functions so the module boundary carries nothing but
 * paths, ints, and a packed long[9] — exactly the shape ScrubStats.kt decodes
 * on Android.
 *
 * The logic (format detection, probe-then-rewrite, atomic commit) is a
 * verbatim port of scrubpony_jni.c, minus the JNI plumbing. Every byte of
 * scrubbing still happens in ./core, unmodified from ScrubPonyDesktop/src.
 */
#ifndef SP_SCRUB_H
#define SP_SCRUB_H

#ifdef __cplusplus
extern "C" {
#endif

/* Scrub inPath into outPath.
 *
 * strict        != 0  also drop the colour profile (APP0/ICC/APP14)
 * noOrientation != 0  do NOT re-emit the minimal orientation-only EXIF block
 *
 * Both paths must be real filesystem paths this process controls; outPath is
 * always written with force=true (the caller generated it). The original at
 * inPath is never modified — a failure leaves it untouched and removes the
 * temp file.
 *
 * Result is packed into out[9], matching the Android ordinal layout:
 *   out[0] status  (sp_status; 0 == SP_OK)
 *   out[1] dropped segments
 *   out[2] kept segments
 *   out[3] input size (bytes)
 *   out[4] output size (bytes)
 *   out[5] hasGps            (1/0)
 *   out[6] orientationMatters(1/0)
 *   out[7] orientationKept   (1/0)
 *   out[8] format            0=JPEG 1=PNG 2=WebP 3=HEIC
 *
 * Returns out[0] (the status) for convenience.
 */
int sp_scrub(const char *inPath, const char *outPath,
             int strict, int noOrientation, long out[9]);

/* Human-readable, lowercase message for a status code (wraps sp_strstatus). */
const char *sp_scrub_status_message(int status);

#ifdef __cplusplus
}
#endif

#endif /* SP_SCRUB_H */
