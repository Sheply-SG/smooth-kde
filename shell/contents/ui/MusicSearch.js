// SPDX-License-Identifier: GPL-3.0-only
.pragma library
// Build one fixed HTTPS destination. Only artist/title, never file paths,
// player ID, track ID, lyrics, account or other metadata.
function spotify(title,artist) {
    if(typeof title!=="string"||typeof artist!=="string")return ""
    const t=title.trim(),a=artist.trim()
    if(!t||!a||t.length>240||a.length>240||/[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]/.test(t+a))return ""
    try{return "https://open.spotify.com/search/"+encodeURIComponent(t+" "+a)}catch(_){return ""}
}
