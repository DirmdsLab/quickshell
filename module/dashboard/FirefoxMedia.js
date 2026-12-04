.pragma library

function duration(seconds) {
    return Number.isFinite(seconds) && seconds > 0 && seconds <= 604800 ? seconds : 0
}

function unpack(value) {
    if (value && typeof value === "object" && "type" in value && "data" in value)
        value = value.data
    return Array.isArray(value) && value.length === 1 ? value[0] : value
}

function readTiming(text, expectedTitle) {
    try {
        const properties = unpack(JSON.parse(text))
        const metadata = unpack(properties?.Metadata)
        if (unpack(metadata?.["xesam:title"]) !== expectedTitle)
            return null
        const microseconds = unpack(properties?.Position)
        return {
            duration: duration(Number(unpack(metadata?.["mpris:length"])) / 1000000),
            position: microseconds == null ? -1 : Number(microseconds) / 1000000
        }
    } catch (error) {
        return null
    }
}

function freshDuration(value, previous) {
    return duration(value) > 0 && (!previous || Math.abs(value - previous) > 0.25)
}

function validPosition(value, length) {
    return Number.isFinite(value) && value >= 0 && value <= (length ? length + 2 : 604800)
}
