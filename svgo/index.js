"use strict";

const { optimize } = require('svgo');
const fs = require('fs');

// The plugins that actually ran with SVGO 1. Older versions of this file also
// listed plugins that SVGO 1 kept disabled when named this way (cleanupListOfValues,
// sortAttrs, removeXMLNS, removeDimensions, removeRasterImages, …). SVGO 4 runs every
// plugin it is given, so those are left out to keep the output the same as before.
// Listed in the order of SVGO's own preset-default; `lossy` marks the ones that only
// run when lossy minification is enabled.
const plugins = [
    { name: 'removeDoctype' },
    { name: 'removeXMLProcInst' },
    { name: 'removeComments' },
    { name: 'removeMetadata', lossy: true },
    { name: 'removeEditorsNSData' },
    { name: 'cleanupAttrs' },
    { name: 'minifyStyles' },
    { name: 'convertStyleToAttrs' },
    { name: 'cleanupIds', lossy: true },
    { name: 'removeUselessDefs', lossy: true },
    { name: 'cleanupNumericValues' },
    { name: 'convertColors' },
    { name: 'removeUnknownsAndDefaults', lossy: true },
    { name: 'removeNonInheritableGroupAttrs' },
    { name: 'removeUselessStrokeAndFill', lossy: true },
    { name: 'cleanupEnableBackground', lossy: true },
    { name: 'removeHiddenElems', lossy: true },
    { name: 'removeEmptyText' },
    { name: 'convertShapeToPath', lossy: true },
    { name: 'moveElemsAttrsToGroup', lossy: true },
    { name: 'moveGroupAttrsToElems' },
    { name: 'collapseGroups', lossy: true },
    { name: 'convertPathData', lossy: true },
    { name: 'convertTransform', lossy: true },
    { name: 'removeEmptyAttrs' },
    { name: 'removeEmptyContainers' },
    { name: 'mergePaths', lossy: true },
    { name: 'removeUnusedNS', lossy: true },
    { name: 'removeDesc', lossy: true },
    { name: 'removeTitle', lossy: true },
    { name: 'removeViewBox', lossy: true },
];

try {
    const useLossy = process.argv[2] == "1";
    const inFile = process.argv[3];
    const outFile = process.argv[4];
    const svgstr = fs.readFileSync(inFile, 'utf8');

    const names = plugins.filter(p => useLossy || !p.lossy).map(p => p.name);
    let result;
    try {
        result = optimize(svgstr, { path: inFile, plugins: names });
    } catch (err) {
        // CSSO (used by minifyStyles) crashes on some invalid CSS, e.g. style="dark",
        // which SVGO 1 tolerated. Rather than skip the whole file, try once more without it.
        if (err.name === 'SvgoParserError') throw err;
        result = optimize(svgstr, { path: inFile, plugins: names.filter(n => n !== 'minifyStyles') });
    }
    if (!result.data) {
        console.error("SVGO returned no data");
        process.exit(1);
    }
    fs.writeFileSync(outFile, result.data);
} catch(err) {
    console.error(err);
    process.exit(1);
}
