import {ByteSink, Codec, Sink, Src} from "@subsquid/scale-codec"
import assert from "assert"
import {ChainDescription} from "./chainDescription"
import {unexpectedCase} from "@subsquid/util-internal"
import {Ti, TypeKind} from "./types"

export interface ExtrinsicSignature {
    address: any
    signature: any
    signedExtensions: any
}


export interface Extrinsic {
    version: number
    call: any
    signature?: ExtrinsicSignature
}

/**
 * The top two bits of the format byte; the low six are the format version.
 */
enum Preamble {
    Bare = 0,
    General = 64,
    Signed = 128,
}


export function decodeExtrinsic(
    rawExtrinsic: string | Uint8Array,
    chainDescription: ChainDescription,
    codec?: Codec
): Extrinsic {
    codec = codec || new Codec(chainDescription.types)

    let src = new Src(rawExtrinsic)
    src.compact()

    let meta = src.u8()
    let version = meta & 0b00111111

    assert([4, 5].includes(version), 'unsupported extrinsic version')

    let preamble = meta & 0b11000000
    switch (preamble) {
        case Preamble.Bare:
            return {
                version,
                call: codec.decode(chainDescription.call, src)
            }
        case Preamble.Signed:
            assert(version == 4, 'signed extrinsics only supported for v4');
            return {
                version,
                signature: codec.decode(chainDescription.signature, src),
                call: codec.decode(chainDescription.call, src)
            }
        case Preamble.General: {
            assert(version == 5, 'general extrinsics only supported for v5')
            // The metadata only describes extension version 0, so any other layout is unknown.
            let extensionVersion = src.u8()
            assert(extensionVersion == 0, `unsupported transaction extension version ${extensionVersion}`)
            // Nobody signs a general extrinsic, so it is stored like an unsigned one. Its extensions
            // are decoded only to reach the call.
            codec.decode(signedExtensionsType(chainDescription), src)
            return {
                version,
                call: codec.decode(chainDescription.call, src)
            }
        }
        default:
            throw unexpectedCase(preamble)
    }
}


/**
 * The extensions' explicit data, as carried by signed extrinsics.
 */
function signedExtensionsType(chainDescription: ChainDescription): Ti {
    let signature = chainDescription.types[chainDescription.signature]
    assert(signature.kind == TypeKind.Composite)
    let field = signature.fields.find(f => f.name == 'signedExtensions')
    assert(field != null, 'signature type has no signedExtensions field')
    return field.type
}


export function encodeExtrinsic(
    extrinsic: Extrinsic,
    chainDescription: ChainDescription,
    codec?: Codec
): Uint8Array {
    assert(extrinsic.version == 4, 'unsupported extrinsic version')
    codec = codec || new Codec(chainDescription.types)
    let sink = new ByteSink()

    let meta = 4
    if (extrinsic.signature) {
        meta |= 0b10000000
    }

    sink.u8(meta)
    if (extrinsic.signature) {
        codec.encode(chainDescription.signature, extrinsic.signature, sink)
    }
    codec.encode(chainDescription.call, extrinsic.call, sink)

    let bytes = sink.toBytes()
    sink = new ByteSink()
    sink.compact(bytes.length)
    sink.bytes(bytes)
    return sink.toBytes()
}


function encodeToSink(
    sink: Sink,
    extrinsic: Extrinsic,
    chainDescription: ChainDescription,
    codec?: Codec
): void {
    assert(extrinsic.version == 4, 'unsupported extrinsic version')
    codec = codec || new Codec(chainDescription.types)

    let meta = 4
    if (extrinsic.signature) {
        meta |= 0b10000000
    }

    sink.u8(meta)
    if (extrinsic.signature) {
        codec.encode(chainDescription.signature, extrinsic.signature, sink)
    }
    codec.encode(chainDescription.call, extrinsic.call, sink)
}
