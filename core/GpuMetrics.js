.pragma library

function metric(value) {
    const text = String(value).trim()
    return /^-?\d+(?:\.\d+)?\s*(?:%|°?C)?$/.test(text) ? Number.parseFloat(text) : undefined
}

function readSnapshot(text) {
    try {
        const devices = JSON.parse(text)
        if (Array.isArray(devices))
            return devices.filter(item => typeof item?.device_name === "string")
    } catch (error) {
        // Older NVTOP builds may return invalid JSON. Driver data is also available.
    }
    return []
}

function gpuVendor(name) {
    if (/nvidia|geforce|quadro/i.test(name))
        return "NVIDIA"
    if (/amd|radeon|ati /i.test(name))
        return "AMD"
    if (/intel|arc /i.test(name))
        return "Intel"
    return ""
}

function pciId(value) {
    const text = String(value ?? "").trim().toLowerCase()
    const match = text.match(/^(?:([0-9a-f]+):)?([0-9a-f]{2}:[0-9a-f]{2}\.[0-7])$/)
    return match ? (match[1] || "0").replace(/^0+(?=[0-9a-f])/, "").padStart(4, "0") + ":" + match[2] : ""
}

function read(text) {
    let snapshot = []
    const drivers = []
    for (const line of text.split("\n")) {
        if (line.startsWith("gpuSnapshot=")) {
            snapshot = readSnapshot(line.slice("gpuSnapshot=".length))
        } else if (line.startsWith("gpuDevice=")) {
            const [id, name, vendor, usage, temp, used, total] = line.slice("gpuDevice=".length).split("\t")
            if (!id || !name)
                continue
            drivers.push({
                id: pciId(id) || id, name: name.trim(), vendor: vendor,
                usage: metric(usage), temp: metric(temp),
                memoryUsed: metric(used), memoryTotal: metric(total), source: "Driver"
            })
        }
    }

    const devices = snapshot.map(item => {
        const name = item.device_name
        const vendor = gpuVendor(name)
        const bus = pciId(item.pci)
        const vendorDrivers = drivers.filter(device => device.vendor === vendor)
        const sameVendorCount = snapshot.filter(device => gpuVendor(device.device_name) === vendor).length
        const driver = bus ? drivers.find(device => device.id === bus)
            : vendorDrivers.length === 1 && sameVendorCount === 1 ? vendorDrivers[0] : undefined
        const nvtopUsage = metric(item.gpu_util)
        const dedicatedMemory = driver?.memoryTotal > 0 && Number.isFinite(driver.memoryUsed)
        return {
            id: driver?.id || bus,
            name: name,
            usage: nvtopUsage ?? driver?.usage,
            temp: metric(item.temp) ?? driver?.temp,
            memoryUsed: dedicatedMemory ? driver.memoryUsed : metric(item.mem_used),
            memoryTotal: dedicatedMemory ? driver.memoryTotal : metric(item.mem_total),
            memoryTitle: dedicatedMemory || vendor === "NVIDIA" ? "VRAM" : "GPU memory",
            source: nvtopUsage !== undefined ? "NVTOP" : driver?.usage !== undefined ? "Driver" : ""
        }
    })
    const reported = new Set(devices.map(device => device.id))
    devices.push(...drivers.filter(device => !reported.has(device.id)))

    const names = new Map()
    for (const device of devices) {
        if (device.id) {
            device.key = "id:" + device.id
        } else {
            const occurrence = (names.get(device.name) || 0) + 1
            names.set(device.name, occurrence)
            device.key = "name:" + device.name + ":" + occurrence
        }
    }
    return devices
}
