.pragma library

// 沿用本地 URL 配置，旧设置只记录了文件，默认等比居中铺满。
function parse(key) {
    const parts = key.split("?crop=")
    const values = (parts[1] || "").split(",").map(Number)
    const valid = values.length === 3 && values[0] >= 1 && values[0] <= 4
        && values[1] >= 0 && values[1] <= 1 && values[2] >= 0 && values[2] <= 1
    return { path: parts[0], zoom: valid ? values[0] : 1,
             panX: valid ? values[1] : 0.5, panY: valid ? values[2] : 0.5 }
}

function encode(view) {
    if (view.zoom === 1 && view.panX === 0.5 && view.panY === 0.5) return view.path
    return view.path + "?crop=" + [view.zoom, view.panX, view.panY].join(",")
}
