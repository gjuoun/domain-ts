export function makeDsl(statuses) {
    const known = new Set(statuses);
    const area = (name, nodes) => ({ name, nodes });
    const feature = (d) => d;
    const defineMap = (m) => m;
    const isStatus = (value) => known.has(value);
    return { statuses, area, feature, defineMap, isStatus };
}
export function flatten(m) {
    const out = [];
    const walk = (nodes, path, areaKey, parent) => {
        for (const segment of Object.keys(nodes)) {
            const def = nodes[segment];
            const key = [...path, segment].join("-");
            out.push({ key, area: areaKey, depth: path.length, def, parent });
            if (def.children)
                walk(def.children, [...path, segment], areaKey, key);
        }
    };
    for (const areaKey of Object.keys(m)) {
        walk(m[areaKey].nodes, [areaKey], areaKey, areaKey);
    }
    return out;
}
