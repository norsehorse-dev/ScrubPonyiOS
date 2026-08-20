/* iOS bridge to the ScrubPony core — thin glue only.
 *
 * A verbatim port of scrubpony_jni.c with the JNI layer removed. Format
 * detection mirrors detect_format() in ScrubPonyDesktop/src/main.c: JPEG's
 * SOI, then PNG's signature, then WebP's RIFF header, then HEIC's ftyp, with a
 * rewind before each attempt because no probe leaves the stream position
 * defined on failure. sp_out_open() is always called with force=true because
 * the output path is one this app just generated and controls.
 */
#include "sp_scrub.h"

#include <string.h>

#include "core/exif.h"
#include "core/io.h"
#include "core/jpeg.h"
#include "core/png.h"
#include "core/pngrewrite.h"
#include "core/webp.h"
#include "core/webprewrite.h"
#include "core/heif.h"
#include "core/heifrewrite.h"
#include "core/policy.h"
#include "core/rewrite.h"
#include "core/scrubpony.h"

/* Format codes packed into out[8], matching ImageFormat's ordinal on the
 * Kotlin side: JPEG=0, PNG=1, WEBP=2, HEIC=3. */
#define FMT_JPEG 0
#define FMT_PNG  1
#define FMT_WEBP 2
#define FMT_HEIF 3

static sp_status detect_format(sp_file *f, int *fmt)
{
    sp_status st;

    st = sp_jpeg_probe(f);
    if (st == SP_OK) { *fmt = FMT_JPEG; return SP_OK; }
    if (st != SP_ERR_NOT_JPEG) return st;

    st = sp_seek(f, 0);
    if (st != SP_OK) return st;

    st = sp_png_probe(f);
    if (st == SP_OK) { *fmt = FMT_PNG; return SP_OK; }
    if (st != SP_ERR_NOT_PNG) return st;

    st = sp_seek(f, 0);
    if (st != SP_OK) return st;

    st = sp_webp_probe(f);
    if (st == SP_OK) { *fmt = FMT_WEBP; return SP_OK; }
    if (st != SP_ERR_NOT_WEBP) return st;

    st = sp_seek(f, 0);
    if (st != SP_OK) return st;

    st = sp_heif_probe(f);
    if (st == SP_OK) { *fmt = FMT_HEIF; return SP_OK; }
    return st;
}

int sp_scrub(const char *inPath, const char *outPath,
             int strict, int noOrientation, long out[9])
{
    long result[9];
    sp_file f;
    sp_out out_file;
    sp_policy pol;
    sp_rewrite_stats stats;
    sp_status st;
    int opened_input = 0;
    int fmt = FMT_JPEG;

    memset(result, 0, sizeof result);
    memset(&pol, 0, sizeof pol);
    pol.strict = strict ? true : false;
    pol.no_orientation = noOrientation ? true : false;

    if (inPath == NULL || outPath == NULL) {
        result[0] = (long)SP_ERR_USAGE;
        goto respond;
    }

    st = sp_open_read(inPath, &f);
    if (st != SP_OK) {
        result[0] = (long)st;
        goto respond;
    }
    opened_input = 1;

    st = detect_format(&f, &fmt);
    if (st != SP_OK) {
        result[0] = (long)st;
        goto respond;
    }

    st = sp_out_open(outPath, &f.attrs, /* force = */ true, &out_file);
    if (st != SP_OK) {
        result[0] = (long)st;
        goto respond;
    }

    switch (fmt) {
    case FMT_PNG:  st = sp_png_rewrite(&f, &out_file, &pol, NULL, &stats); break;
    case FMT_WEBP: st = sp_webp_rewrite(&f, &out_file, &pol, NULL, &stats); break;
    case FMT_HEIF: st = sp_heif_rewrite(&f, &out_file, &pol, NULL, &stats); break;
    default:       st = sp_rewrite(&f, &out_file, &pol, NULL, &stats); break;
    }
    if (st != SP_OK) {
        /* Nothing is published: original untouched, temp file removed. This
         * covers SP_ERR_UNSUPPORTED too — a valid HEIC whose layout the
         * rewriter will not touch — which the Swift side reports as its own
         * outcome rather than a corrupt-file failure. */
        sp_out_abort(&out_file);
        result[0] = (long)st;
        result[8] = (long)fmt;
        goto respond;
    }

    st = sp_out_commit(&out_file);
    if (st != SP_OK) {
        sp_out_abort(&out_file);
        result[0] = (long)st;
        result[8] = (long)fmt;
        goto respond;
    }

    result[0] = (long)SP_OK;
    result[1] = (long)stats.dropped;
    result[2] = (long)stats.kept;
    result[3] = (long)stats.in_size;
    result[4] = (long)stats.out_size;
    result[5] = (stats.have_exif && stats.exif.has_gps) ? 1 : 0;
    result[6] = (stats.have_exif && sp_exif_orientation_matters(stats.exif.orientation)) ? 1 : 0;
    result[7] = stats.orientation_kept ? 1 : 0;
    result[8] = (long)fmt;

respond:
    if (opened_input)
        sp_close(&f);

    memcpy(out, result, sizeof result);
    return (int)result[0];
}

const char *sp_scrub_status_message(int status)
{
    return sp_strstatus((sp_status)status);
}
