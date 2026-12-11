// Mud on the camera lens, for a camera low over the ground (a ground vehicle's). Like water, the mud lies on the lens and the
// camera is focused far away, so it is never sharp:
//  - splashes are soft, irregular brown blots that block most of the light, denser towards the bottom of the frame,
//    where the wheels or tracks throw the mud;
//  - fine spatter around them, and a thin film that makes the whole picture hazier and softer;
//  - the picture under thin mud is blurred; thick mud only shows the light that scatters through it.
// The pattern is procedural and fixed on the lens by a seed, and it grows with the amount. Include after FpvCamera.hlsl.
#ifndef UFORCE_FPV_LENS_DIRT_INCLUDED
#define UFORCE_FPV_LENS_DIRT_INCLUDED

// x: how dirty the lens is (0 clean, 1 the most the lens gets), y: seed of the pattern.
float4 _LensDirt;

float FpvDirtHash(float2 p)
{
    p = frac(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return frac(p.x * p.y);
}

float FpvDirtNoise(float2 p)
{
    float2 cell = floor(p);
    float2 f = frac(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = FpvDirtHash(cell);
    float b = FpvDirtHash(cell + float2(1.0, 0.0));
    float c = FpvDirtHash(cell + float2(0.0, 1.0));
    float d = FpvDirtHash(cell + float2(1.0, 1.0));
    return lerp(lerp(a, b, u.x), lerp(c, d, u.x), u.y);
}

float FpvDirtFbm(float2 p)
{
    float value = 0.0;
    float amplitude = 0.5;
    [unroll]
    for (int octave = 0; octave < 4; octave++)
    {
        value += FpvDirtNoise(p) * amplitude;
        p = p * 2.03 + float2(17.1, 9.4);
        amplitude *= 0.5;
    }

    return value / 0.9375;
}

float4 FpvLensDirtOver(float2 uv, float4 colour)
{
    float amount = saturate(_LensDirt.x);
    float aspect = _VideoTexelSize.z / max(_VideoTexelSize.w, 1.0);
    float2 p = float2(uv.x * aspect, uv.y);
    // The seed moves the pattern within a bounded patch of the noise: far from zero the hash loses float precision and the
    // blots turn into blocks.
    float2 seed = frac(_LensDirt.y * float2(0.1731, 0.3173)) * 64.0;

    // The mud thrown up from the ground lands on the lower part of the lens first.
    float low = 1.0 - smoothstep(0.0, 0.9, uv.y);
    float coverage = amount * (0.5 + 0.8 * low);

    float blots = FpvDirtFbm(p * 3.2 + seed);
    float blotLevel = 1.0 - coverage * 0.7;
    float blot = smoothstep(blotLevel, blotLevel + 0.2, blots);

    float spatter = FpvDirtFbm(p * 13.0 + seed * 1.7);
    float spatterLevel = 1.0 - coverage * 0.4;
    float speck = smoothstep(spatterLevel, spatterLevel + 0.07, spatter) * saturate(amount * 2.0);

    float mud = saturate(max(blot, speck * 0.8));
    float film = amount * (0.2 + 0.3 * low) * FpvDirtFbm(p * 1.4 + seed * 0.3);

    float2 sceneUV = FpvLensUV(uv);
    float3 around = FpvSampleVideo(sceneUV, 6.0).rgb;
    float3 blurred = FpvSampleVideo(sceneUV, 4.0).rgb;
    float3 seen = lerp(colour.rgb, blurred, saturate(mud * 1.5 + film * 1.5));
    seen = lerp(seen, seen * 0.7 + around * 0.35, saturate(film));

    // Mud is dark and brown; the light around reaches its face and a little scatters through it.
    float light = dot(around, float3(0.299, 0.587, 0.114));
    float3 mudColour = float3(0.36, 0.28, 0.19) * (light * 0.9 + 0.015);
    float opacity = mud * lerp(0.6, 0.92, saturate((blots - blotLevel) * 4.0));
    seen = lerp(seen, mudColour, opacity);
    return float4(seen, colour.a);
}

float4 FpvLensDirt(float2 uv, float4 colour)
{
    float4 result = colour;
    [branch]
    if (_LensDirt.x > 0.001)
        result = FpvLensDirtOver(uv, colour);

    return result;
}

#endif
