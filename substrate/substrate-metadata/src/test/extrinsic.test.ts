import {Codec, Src} from "@subsquid/scale-codec"
import {unexpectedCase} from "@subsquid/util-internal"
import assert from "assert"
import {expect} from "expect"
import {readFileSync} from "fs"
import {join} from "path"
import {gunzipSync} from "zlib"
import {ChainDescription, getChainDescriptionFromMetadata} from "../chainDescription"
import {decodeMetadata} from "../codec"
import {decodeExtrinsic, Extrinsic} from "../extrinsic"


// tsc doesn't copy fixtures, so read them from the sources.
const FIXTURES = join(__dirname, '../../src/test')

/**
 * Chainflip's runtime metadata and extrinsics of every format, captured from a node.
 */
const description = getChainDescriptionFromMetadata(
    decodeMetadata(gunzipSync(readFileSync(join(FIXTURES, 'chainflip-metadata.scale.gz'))))
)
const codec = new Codec(description.types)
const vectors: Record<string, string> = JSON.parse(
    readFileSync(join(FIXTURES, 'chainflip-extrinsics.json'), 'utf8')
)

/**
 * `decodeExtrinsic` before general extrinsics were supported.
 */
function decodeExtrinsicBefore(rawExtrinsic: string, chainDescription: ChainDescription): Extrinsic {
    let src = new Src(rawExtrinsic)
    src.compact()
    let meta = src.u8()
    let version = meta & 0b01111111
    assert([4, 5].includes(version), 'unsupported extrinsic version')
    let preamble = meta & 0b11000000
    switch (preamble) {
        case 0:
            return {version, call: codec.decode(chainDescription.call, src)}
        case 128:
            assert(version == 4, 'signed extrinsics only supported for v4')
            return {
                version,
                signature: codec.decode(chainDescription.signature, src),
                call: codec.decode(chainDescription.call, src)
            }
        default:
            throw unexpectedCase(preamble)
    }
}

const remark = {__kind: 'System', value: {__kind: 'remark', remark: Buffer.from([0x12, 0x34])}}


describe('decodeExtrinsic', function () {
    for (let name of ['v4Signed', 'v4Bare', 'v5Bare']) {
        it(`decodes ${name} exactly as before`, function () {
            expect(decodeExtrinsic(vectors[name], description, codec))
                .toEqual(decodeExtrinsicBefore(vectors[name], description))
        })
    }

    it('decodes v4 signed', function () {
        let ex = decodeExtrinsic(vectors.v4Signed, description, codec)
        expect(ex.version).toBe(4)
        expect(ex.call).toEqual(remark)
        expect(ex.signature?.signedExtensions.CheckNonce).toBe(5)
        expect(ex.signature?.signedExtensions.ChargeTransactionPayment).toBe(7n)
    })

    it('decodes v5 bare', function () {
        expect(decodeExtrinsic(vectors.v5Bare, description, codec)).toEqual({version: 5, call: remark})
    })

    it('decodes general (v5) at extension version 0 like an unsigned extrinsic', function () {
        expect(decodeExtrinsic(vectors.v5General, description, codec)).toEqual({version: 5, call: remark})
    })

    it('was rejected before', function () {
        expect(() => decodeExtrinsicBefore(vectors.v5General, description)).toThrow('unsupported extrinsic version')
    })

    it('rejects extension versions the metadata does not describe', function () {
        expect(() => decodeExtrinsic(vectors.v5GeneralVersion1, description, codec))
            .toThrow('unsupported transaction extension version 1')
    })
})
