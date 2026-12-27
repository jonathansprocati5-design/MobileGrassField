Shader "MobileGrassField/StylizedGrass"
{
    Properties
    {
        _BaseColor ("Base Color (Root)", Color) = (0.14, 0.34, 0.13, 1.0)
        _TipColor ("Tip Color", Color) = (0.48, 0.76, 0.25, 1.0)
        _TranslucencyColor ("Sun Translucency Color", Color) = (0.78, 0.92, 0.35, 1.0)
        _AmbientTint ("Sky Ambient Tint", Color) = (0.36, 0.50, 0.54, 1.0)
        _ColorVariation ("World Color Variation", Range(0.0, 0.35)) = 0.12

        _WindSpeed ("Wind Speed", Range(0.0, 6.0)) = 1.8
        _WindStrength ("Wind Strength", Range(0.0, 0.6)) = 0.18
        _WindFrequency ("Wind Wave Frequency", Range(0.05, 1.5)) = 0.32
        _WindDirection ("Wind Direction (XZ)", Vector) = (1.0, 0.0, 0.45, 0.0)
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

            // Grama geométrica sem alpha-clip evita overdraw e penalidades em GPUs mobile (TBDR).
            Cull Off
            ZWrite On

            HLSLPROGRAM
            #pragma target 3.0
            #pragma vertex vert
            #pragma fragment frag

            #pragma multi_compile_fog
            #pragma multi_compile_instancing

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            CBUFFER_START(UnityPerMaterial)
                half4 _BaseColor;
                half4 _TipColor;
                half4 _TranslucencyColor;
                half4 _AmbientTint;
                half _ColorVariation;
                half _WindSpeed;
                half _WindStrength;
                half _WindFrequency;
                half4 _WindDirection;
            CBUFFER_END

            struct Attributes
            {
                float4 positionOS : POSITION;
                half3 normalOS    : NORMAL;
                half2 uv          : TEXCOORD0;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                half heightFactor : TEXCOORD0;
                half fogFactor    : TEXCOORD1;
                half colorPatch   : TEXCOORD2;
                half3 viewDirWS   : TEXCOORD3;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            Varyings vert(Attributes input)
            {
                Varyings output;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, output);

                float3 positionWS = TransformObjectToWorld(input.positionOS.xyz);

                // Apenas a parte superior da lâmina se curva com o vento (raiz fixa no chão).
                half height = saturate(input.uv.y);
                half bendWeight = height * height;

                half2 windDir = normalize(_WindDirection.xz + half2(0.0001, 0.0));
                half wavePhase = (positionWS.x * windDir.x + positionWS.z * windDir.y) * _WindFrequency;
                half primaryWave = sin(_Time.y * _WindSpeed + wavePhase);
                half gustWave = sin(_Time.y * (_WindSpeed * 0.45) + wavePhase * 0.35) * 0.5 + 0.5;

                half displacement = (primaryWave * 0.65 + gustWave * 0.35) * _WindStrength * bendWeight;
                positionWS.x += windDir.x * displacement;
                positionWS.z += windDir.y * displacement;
                positionWS.y -= abs(displacement) * 0.22;

                output.positionCS = TransformWorldToHClip(positionWS);
                output.heightFactor = height;
                output.fogFactor = (half)ComputeFogFactor(output.positionCS.z);

                // Variação orgânica suave por região da planície sem custo de textura.
                half patchNoise = sin(positionWS.x * 0.17) * cos(positionWS.z * 0.19) * 0.5 + 0.5;
                output.colorPatch = patchNoise;
                output.viewDirWS = (half3)GetWorldSpaceNormalizeViewDir(positionWS);

                return output;
            }

            half4 frag(Varyings input) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(input);

                Light mainLight = GetMainLight();
                half3 lightDir = (half3)mainLight.direction;
                half3 lightColor = (half3)mainLight.color;

                // Gradiente da raiz para a ponta com pequena variação por manchas no campo.
                half3 albedo = lerp(_BaseColor.rgb, _TipColor.rgb, input.heightFactor);
                half patchShift = (input.colorPatch - 0.5h) * _ColorVariation;
                albedo = saturate(albedo + half3(patchShift * 0.7h, patchShift, patchShift * 0.3h));

                // Iluminação estilizada barata: normal apontada para cima + wrap suave para evitar faces pretas.
                half ndotl = saturate(lightDir.y * 0.65h + 0.35h);
                half tipLightBoost = lerp(0.55h, 1.05h, input.heightFactor);

                // Brilho translúcido sutil nas pontas quando olhando contra o sol.
                half backLight = saturate(dot(input.viewDirWS, -lightDir));
                half3 translucency = _TranslucencyColor.rgb * (backLight * backLight * input.heightFactor * 0.35h);

                half3 lighting = lightColor * (ndotl * tipLightBoost) + _AmbientTint.rgb * 0.42h;
                half3 finalColor = albedo * lighting + translucency;

                finalColor = MixFog(finalColor, input.fogFactor);
                return half4(finalColor, 1.0h);
            }
            ENDHLSL
        }
    }

    FallBack Off
}
