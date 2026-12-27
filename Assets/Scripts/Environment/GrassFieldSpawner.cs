using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;

namespace MobileGrassField.Environment
{
    /// <summary>
    /// Renderiza milhares de tufos de grama na planície usando GPU Instancing por chunks espaciais.
    /// Zero GameObjects individuais por grama e zero alocações de memória por frame (sem GC spikes).
    /// </summary>
    [ExecuteAlways]
    public sealed class GrassFieldSpawner : MonoBehaviour
    {
        private const int MaxInstancesPerBatch = 1023;

        [Header("Material")]
        [SerializeField] private Material grassMaterial;

        [Header("Área e Densidade")]
        [SerializeField, Min(10f)] private float fieldSize = 96f;
        [SerializeField, Range(8f, 32f)] private float chunkSize = 16f;
        [SerializeField, Range(40, 1023)] private int tuftsPerChunk = 320;
        [SerializeField] private int randomSeed = 42;

        [Header("Otimização Mobile (Culling)")]
        [SerializeField, Range(15f, 90f)] private float maxRenderDistance = 44f;

        [Header("Forma da Grama")]
        [SerializeField, Range(0.15f, 1.2f)] private float minHeight = 0.35f;
        [SerializeField, Range(0.2f, 1.5f)] private float maxHeight = 0.68f;
        [SerializeField, Range(0.04f, 0.25f)] private float bladeWidth = 0.11f;

        private sealed class GrassChunk
        {
            public Vector3 Center;
            public Bounds Bounds;
            public Matrix4x4[] Matrices;
        }

        private readonly List<GrassChunk> _chunks = new List<GrassChunk>();
        private readonly Plane[] _frustumPlanes = new Plane[6];
        private Mesh _tuftMesh;
        private RenderParams _renderParams;
        private bool _isInitialized;

        public void Configure(Material material, float size)
        {
            grassMaterial = material;
            fieldSize = size;
            RebuildField();
        }

        private void OnEnable()
        {
            RebuildField();
        }

        private void OnDisable()
        {
            ReleaseProceduralMesh();
            _chunks.Clear();
            _isInitialized = false;
        }

        private void OnValidate()
        {
            if (maxHeight < minHeight)
            {
                maxHeight = minHeight + 0.05f;
            }

            if (isActiveAndEnabled)
            {
                RebuildField();
            }
        }

        public void RebuildField()
        {
            ReleaseProceduralMesh();
            _chunks.Clear();
            _isInitialized = false;

            if (grassMaterial == null)
            {
                Shader shader = Shader.Find("MobileGrassField/StylizedGrass");
                if (shader == null)
                {
                    return;
                }

                grassMaterial = new Material(shader)
                {
                    name = "RuntimeStylizedGrassMat",
                    enableInstancing = true
                };
            }
            else if (!grassMaterial.enableInstancing)
            {
                grassMaterial.enableInstancing = true;
            }

            _tuftMesh = BuildGrassTuftMesh(bladeWidth);

            _renderParams = new RenderParams(grassMaterial)
            {
                shadowCastingMode = ShadowCastingMode.Off,
                receiveShadows = false,
                layer = gameObject.layer
            };

            BuildChunks();
            _isInitialized = true;
        }

        private void Update()
        {
            if (!_isInitialized || _tuftMesh == null || grassMaterial == null)
            {
                return;
            }

            bool useFrustum = Application.isPlaying && Camera.main != null;
            Vector3 cameraPos = useFrustum ? Camera.main.transform.position : Vector3.zero;

            if (useFrustum)
            {
                GeometryUtility.CalculateFrustumPlanes(Camera.main, _frustumPlanes);
            }

            float maxDistSq = (maxRenderDistance + chunkSize * 0.75f) * (maxRenderDistance + chunkSize * 0.75f);

            for (int i = 0; i < _chunks.Count; i++)
            {
                GrassChunk chunk = _chunks[i];

                if (useFrustum)
                {
                    Vector3 delta = chunk.Center - cameraPos;
                    delta.y = 0f;
                    if (delta.sqrMagnitude > maxDistSq)
                    {
                        continue;
                    }

                    if (!GeometryUtility.TestPlanesAABB(_frustumPlanes, chunk.Bounds))
                    {
                        continue;
                    }
                }

                _renderParams.worldBounds = chunk.Bounds;
                Graphics.RenderMeshInstanced(_renderParams, _tuftMesh, 0, chunk.Matrices);
            }
        }

        private void BuildChunks()
        {
            int chunksPerAxis = Mathf.Max(1, Mathf.CeilToInt(fieldSize / chunkSize));
            float actualChunkSize = fieldSize / chunksPerAxis;
            float halfField = fieldSize * 0.5f;
            int countPerChunk = Mathf.Clamp(tuftsPerChunk, 1, MaxInstancesPerBatch);

            System.Random rng = new System.Random(randomSeed);
            Vector3 origin = transform.position;

            for (int cz = 0; cz < chunksPerAxis; cz++)
            {
                for (int cx = 0; cx < chunksPerAxis; cx++)
                {
                    float minX = origin.x - halfField + cx * actualChunkSize;
                    float minZ = origin.z - halfField + cz * actualChunkSize;

                    Matrix4x4[] matrices = new Matrix4x4[countPerChunk];

                    for (int i = 0; i < countPerChunk; i++)
                    {
                        float rx = (float)rng.NextDouble();
                        float rz = (float)rng.NextDouble();
                        float rotY = (float)rng.NextDouble() * 360f;
                        float heightScale = Mathf.Lerp(minHeight, maxHeight, (float)rng.NextDouble());
                        float widthScale = Mathf.Lerp(0.85f, 1.25f, (float)rng.NextDouble());

                        Vector3 pos = new Vector3(
                            minX + rx * actualChunkSize,
                            origin.y,
                            minZ + rz * actualChunkSize);

                        Quaternion rot = Quaternion.Euler(0f, rotY, 0f);
                        Vector3 scale = new Vector3(widthScale, heightScale, widthScale);

                        matrices[i] = Matrix4x4.TRS(pos, rot, scale);
                    }

                    Vector3 center = new Vector3(
                        minX + actualChunkSize * 0.5f,
                        origin.y + maxHeight * 0.5f,
                        minZ + actualChunkSize * 0.5f);

                    Bounds bounds = new Bounds(
                        center,
                        new Vector3(actualChunkSize + 1f, maxHeight + 1f, actualChunkSize + 1f));

                    _chunks.Add(new GrassChunk
                    {
                        Center = center,
                        Bounds = bounds,
                        Matrices = matrices
                    });
                }
            }
        }

        /// <summary>
        /// Cria um tufo leve com 3 lâminas em ângulo (9 triângulos no total) e UVs verticais para dobra de vento.
        /// </summary>
        private static Mesh BuildGrassTuftMesh(float width)
        {
            const int bladeCount = 3;
            Vector3[] vertices = new Vector3[bladeCount * 5];
            Vector3[] normals = new Vector3[bladeCount * 5];
            Vector2[] uvs = new Vector2[bladeCount * 5];
            int[] triangles = new int[bladeCount * 9];

            float halfWidth = width * 0.5f;

            for (int b = 0; b < bladeCount; b++)
            {
                float angleRad = (b * 120f + 15f) * Mathf.Deg2Rad;
                Quaternion rot = Quaternion.Euler(0f, angleRad * Mathf.Rad2Deg, 0f);
                Vector3 offset = rot * new Vector3(0f, 0f, width * 0.35f);

                int vBase = b * 5;
                int tBase = b * 9;

                // 5 vértices por lâmina: base L/R, meio L/R (com leve curvatura) e ponta.
                vertices[vBase + 0] = offset + rot * new Vector3(-halfWidth, 0f, 0f);
                vertices[vBase + 1] = offset + rot * new Vector3(halfWidth, 0f, 0f);
                vertices[vBase + 2] = offset + rot * new Vector3(-halfWidth * 0.62f, 0.52f, 0.06f);
                vertices[vBase + 3] = offset + rot * new Vector3(halfWidth * 0.62f, 0.52f, 0.06f);
                vertices[vBase + 4] = offset + rot * new Vector3(0f, 1.0f, 0.16f);

                uvs[vBase + 0] = new Vector2(0f, 0f);
                uvs[vBase + 1] = new Vector2(1f, 0f);
                uvs[vBase + 2] = new Vector2(0f, 0.52f);
                uvs[vBase + 3] = new Vector2(1f, 0.52f);
                uvs[vBase + 4] = new Vector2(0.5f, 1f);

                for (int n = 0; n < 5; n++)
                {
                    normals[vBase + n] = Vector3.up;
                }

                // 3 triângulos por lâmina
                triangles[tBase + 0] = vBase + 0;
                triangles[tBase + 1] = vBase + 2;
                triangles[tBase + 2] = vBase + 1;

                triangles[tBase + 3] = vBase + 1;
                triangles[tBase + 4] = vBase + 2;
                triangles[tBase + 5] = vBase + 3;

                triangles[tBase + 6] = vBase + 2;
                triangles[tBase + 7] = vBase + 4;
                triangles[tBase + 8] = vBase + 3;
            }

            Mesh mesh = new Mesh
            {
                name = "StylizedGrassTuft_LowPoly"
            };
            mesh.SetVertices(vertices);
            mesh.SetNormals(normals);
            mesh.SetUVs(0, uvs);
            mesh.SetTriangles(triangles, 0);
            mesh.RecalculateBounds();
            return mesh;
        }

        private void ReleaseProceduralMesh()
        {
            if (_tuftMesh == null)
            {
                return;
            }

            if (Application.isPlaying)
            {
                Destroy(_tuftMesh);
            }
            else
            {
                DestroyImmediate(_tuftMesh);
            }

            _tuftMesh = null;
        }
    }
}
