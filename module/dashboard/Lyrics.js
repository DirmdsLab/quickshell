.pragma library

function stripMediaExtension(value) {
    return String(value || "").trim().replace(/\.(?:mp4|m4v|mkv|webm|mov|avi|wmv|mpg|mpeg|ts|m2ts|3gp|flv|ogv|mp3|m4a|flac|wav|aac|ogg|oga|opus|wma|aiff?|alac|ape|mka|ac3)\s*$/i, "").trim()
}

function titleKey(title) {
    return stripMediaExtension(title).normalize("NFKC").replace(/\s+/g, " ").toLowerCase()
}

function trackDetails(title, artist) {
    let track = stripMediaExtension(title)
        .replace(/\s*[\[(](?:(?:official\s+)?(?:music\s+video|lyric[s]?\s+video|video|audio)|lyrics)[\])]/gi, "")
    track = stripMediaExtension(track)
    let performer = String(artist || "").trim()
    const separator = track.indexOf(" - ")
    if (!performer && separator > 0) {
        performer = track.slice(0, separator).trim()
        track = track.slice(separator + 3).trim()
    }
    return { title: track, artist: performer }
}

function lookupKey(details, album) {
    return JSON.stringify([titleKey(details.title), details.artist, album || ""])
}

function hasLyrics(record) {
    return !!record && (record.instrumental === true
        || (typeof record.syncedLyrics === "string" && !!record.syncedLyrics.trim())
        || (typeof record.plainLyrics === "string" && !!record.plainLyrics.trim()))
}

function bestMatch(records, details, album, duration) {
    const normalizedTitle = titleKey(details.title)
    const normalizedArtist = details.artist.toLowerCase()
    const normalizedAlbum = String(album || "").trim().toLowerCase()
    let chosen = null
    let best = -1

    for (const record of records) {
        if (titleKey(record.trackName || record.name) !== normalizedTitle)
            continue
        if (normalizedArtist && String(record.artistName || "").trim().toLowerCase() !== normalizedArtist)
            continue

        const hasDuration = duration > 0 && Number(record.duration) > 0
        const difference = hasDuration ? Math.abs(duration - record.duration) : Infinity
        if ((!normalizedArtist && difference > 4) || (hasDuration && difference > 15))
            continue

        const score = (record.syncedLyrics ? 4 : 0) + (difference <= 4 ? 6 : 0)
            + (normalizedAlbum && normalizedAlbum === String(record.albumName || "").trim().toLowerCase() ? 3 : 0)
        if (score > best) {
            best = score
            chosen = record
        }
    }
    return chosen
}

function parse(record) {
    if (!record)
        return { timed: false, lines: [] }

    const lines = []
    const synced = String(record.syncedLyrics || "")
    const offsetMatch = synced.match(/^\s*\[offset:\s*([+-]?\d+)\s*\]/im)
    const secondsOffset = offsetMatch ? Number(offsetMatch[1]) / 1000 : 0

    for (const line of synced.split(/\r?\n/)) {
        const timestamp = /\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]/g
        const words = line.replace(timestamp, "").replace(/<\d+:\d+(?:[.:]\d+)?>/g, "").trim()
        timestamp.lastIndex = 0
        let match
        while ((match = timestamp.exec(line)) !== null) {
            const fraction = Number("0." + (match[3] || "0"))
            const time = Number(match[1]) * 60 + Number(match[2]) + fraction - secondsOffset
            lines.push({ time: Math.max(0, time), words: words })
        }
    }

    if (lines.some(line => line.words)) {
        lines.sort((a, b) => a.time - b.time)
        return { timed: true, lines: lines }
    }

    return {
        timed: false,
        lines: String(record.plainLyrics || "").split(/\r?\n/)
            .map(words => ({ words: words.trim() })).filter(line => !!line.words)
    }
}

function lineAt(lines, time) {
    let low = 0
    let high = lines.length
    while (low < high) {
        const middle = Math.floor((low + high) / 2)
        if (lines[middle].time <= time)
            low = middle + 1
        else
            high = middle
    }
    return low - 1
}
