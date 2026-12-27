Shader "MobileGrassField/StylizedPlain"
{
    Properties
    {
        _PrimaryColor ("Grass Ground Color A", Color) = (0.18, 0.41, 0.16, 1.0)
        _SecondaryColor ("Grass Ground Color B", Color) = (0.26, 0.50, 0.19, 1.0)
        _PathTintColor ("Subtle Earth/Dry Tint", Color) = (0.31, 0.43, 0.18, 1.0)
        _AmbientTint ("Sky Ambient Tint", Color) = (0.38, 0.52, 0.58, 1.0)
        _NoiseScale ("Patch Scale", Range(0.01, 0.5)) = 0.08
        _DetailScale ("Detail Scale", Range(0.1, 2.0)) = 0.55
    }

    SubShader
    {
        Tags
        {
            "RenderType" = "Opaque"
            "RenderPipeline" = "UniversalPipeline"
            "Queue" = "Geometry"
        }

        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode" = "UniversalForward" }

            HLSLPROGRAM
            #pragma target 3.0
            #pragma vertex vert
            #pragma fragment frag

            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE
            #pragma multi_compile_fragment _ _SHADOWS_SOFT
            #pragma multi_compile_fog

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            CBUFFER_START(UnityPerMaterial)
                half4 _PrimaryColor;
                half4 _SecondaryColor;
                half4 _PathTintColor;
                half4 _AmbientTint;
                half _NoiseScale;
                half _DetailScale;
            CBUFFER_END

            struct Attributes
            {
                float4 positionOS : POSITION;
                half3 normalOS    : NORMAL;
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionWS : TEXCOORD0;
                half3 normalWS    : TEXCOORD1;
                half fogFactor    : TEXCOORD2;
            };

            // Ruído procedural barato em 2D para evitar custo de amostragem de múltiplas texturas na GPU.
            half Hash21(half2 p)
            {
                p = frac(p * half2(123.34h, 456.21h));
                p += dot(p, p + 45.32h);
                return frac(p.x * p.y);
            }

            half ValueNoise(half2 uv)
            {
                half2 i = floor(uv);
                half2 f = frac(uv);
                f = f * f * (3.0h - 2.0h * f);

                half a = Hash21(i);
                half b = Hash21(i + half2(1.0h, 0.0h));
                half c = Hash21(i + half2(0.0h, 1.0h));
                half d = Hash21(i + half2(1.0h, 1.0h));

                return lerp(lerp(a, b, f.x), lerp(c, d, f.x), f.y);
            }

            Varyings vert(Attributes input)
            {
                Varyings output;
                output.positionWS = TransformObjectToWorld(input.positionOS.xyz);
                output.positionCS = TransformWorldToHClip(output.positionWS);
                output.normalWS = (half3)TransformObjectToWorldNormal(input.normalOS);
                output.fogFactor = (half)ComputeFogFactor(output.positionCS.z);
                return output;
            }

            half4 frag(Varyings input) : SV_Target
            {
                half2 worldXZ = (half2)input.positionWS.xz;

                half macroPatch = ValueNoise(worldXZ * _NoiseScale);
                half microDetail = ValueNoise(worldXZ * _DetailScale);

                half3 albedo = lerp(_PrimaryColor.rgb, _SecondaryColor.rgb, macroPatch);
                albedo = lerp(albedo, _PathTintColor.rgb, smoothstep(0.62h, 0.92h, microDetail) * 0.35h);

                float4 shadowCoord = TransformWorldToShadowCoord(input.positionWS);
                Light mainLight = GetMainLight(shadowCoord);

                half3 normalWS = normalize(input.normalWS);
                half ndotl = saturate(dot(normalWS, (half3)mainLight.direction));
                half shadow = (half)mainLight.shadowAttenuation;

                // Iluminação leve: 1 luz direcional com sombra suave + luz ambiente estilizada do céu.
                half3 directLight = (half3)mainLight.color * (ndotl * shadow);
                half3 ambientLight = _AmbientTint.rgb * 0.45h;

                half3 finalColor = albedo * (directLight + ambientLight);
                finalColor = MixFog(finalColor, input.fogFactor);
                return half4(finalColor, 1.0h);
            }
            ENDHLSL
        }
    }

    FallBack Off
}
