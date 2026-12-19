using Kinetika.Core;
using Kinetika.Interaction;
using Kinetika.Player;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.SceneManagement;

namespace Kinetika.EditorTools
{
    /// <summary>
    /// Builds the M1 test scene: bootstrap, XR rig, two physical hands, a small room, a light cube and a heavy
    /// block. All geometry is placeholder (Unity primitives, named TODO_placeholder_*) until the Mint and
    /// Spline assets arrive in M3/M4.
    /// </summary>
    public static class SceneBuilder
    {
        public const string ScenePath = "Assets/_Project/Scenes/Bootstrap.unity";
        const string MaterialFolder = "Assets/_Project/Materials/Placeholder";

        // Hand placeholder, relative to the controller grip pose. Left palm faces +X, right palm faces -X.
        static readonly Vector3 HandSize = new Vector3(0.05f, 0.09f, 0.11f);
        const float PalmOffset = 0.03f;

        [MenuItem("Kinetika/Scenes/Rebuild M1 test scene")]
        public static void BuildBootstrapScene()
        {
            EnsureFolder("Assets/_Project/Scenes");
            EnsureFolder(MaterialFolder);

            Material gunmetal = PlaceholderMaterial("Placeholder_Gunmetal", "#5A6270");
            Material graphite = PlaceholderMaterial("Placeholder_Graphite", "#2B2F36");
            Material orange = PlaceholderMaterial("Placeholder_Orange", "#FF7A1A");
            Material offWhite = PlaceholderMaterial("Placeholder_OffWhite", "#E6E4DD");
            Material teal = PlaceholderMaterial("Placeholder_Teal", "#19E3D0");

            Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);

            new GameObject("Bootstrap", typeof(KinetikaBootstrap));

            Light sun = new GameObject("Directional Light").AddComponent<Light>();
            sun.type = LightType.Directional;
            sun.intensity = 1.1f;
            sun.shadows = LightShadows.Soft;
            sun.transform.rotation = Quaternion.Euler(50f, -30f, 0f);

            int environment = LayerMask.NameToLayer(KinetikaLayers.Environment);
            int props = LayerMask.NameToLayer(KinetikaLayers.Props);
            int handLayer = LayerMask.NameToLayer(KinetikaLayers.PlayerHand);

            GameObject room = new GameObject("Room_TODO_placeholder");
            Block("TODO_placeholder_floor", new Vector3(0f, -0.1f, 0f), new Vector3(10f, 0.2f, 10f), gunmetal, environment, true, room.transform);
            Block("TODO_placeholder_wall_north", new Vector3(0f, 1.5f, 5f), new Vector3(10f, 3f, 0.2f), graphite, environment, true, room.transform);
            Block("TODO_placeholder_wall_south", new Vector3(0f, 1.5f, -5f), new Vector3(10f, 3f, 0.2f), graphite, environment, true, room.transform);
            Block("TODO_placeholder_wall_east", new Vector3(5f, 1.5f, 0f), new Vector3(0.2f, 3f, 10f), graphite, environment, true, room.transform);
            Block("TODO_placeholder_wall_west", new Vector3(-5f, 1.5f, 0f), new Vector3(0.2f, 3f, 10f), graphite, environment, true, room.transform);
            Block("TODO_placeholder_table", new Vector3(0f, 0.375f, 0.7f), new Vector3(1.2f, 0.75f, 0.6f), graphite, environment, true, room.transform);
            Block("TODO_placeholder_test_wall", new Vector3(-0.9f, 1f, 0.6f), new Vector3(0.1f, 2f, 1.2f), offWhite, environment, true, room.transform);

            GameObject cube = Block("TODO_placeholder_grab_cube", new Vector3(0f, 0.83f, 0.6f), Vector3.one * 0.15f, orange, props, false, null);
            MakeGrabbable(cube, 1f, false);
            GameObject heavy = Block("TODO_placeholder_heavy_block", new Vector3(1.1f, 0.25f, 0.9f), Vector3.one * 0.5f, offWhite, props, false, null);
            MakeGrabbable(heavy, 25f, true);

            GameObject rig = new GameObject("PlayerRig");
            GameObject trackingSpace = new GameObject("TrackingSpace");
            trackingSpace.transform.SetParent(rig.transform, false);

            GameObject cameraObject = new GameObject("Main Camera");
            cameraObject.tag = "MainCamera";
            cameraObject.transform.SetParent(trackingSpace.transform, false);
            cameraObject.transform.localPosition = new Vector3(0f, 1.6f, 0f);
            Camera camera = cameraObject.AddComponent<Camera>();
            camera.nearClipPlane = 0.02f;
            camera.farClipPlane = 200f;
            cameraObject.AddComponent<AudioListener>();
            cameraObject.AddComponent<HeadPoseDriver>();

            Transform leftTarget = ControllerTarget(trackingSpace.transform, "LeftControllerTarget", Hand.Left, new Vector3(-0.2f, 1.1f, 0.3f));
            Transform rightTarget = ControllerTarget(trackingSpace.transform, "RightControllerTarget", Hand.Right, new Vector3(0.2f, 1.1f, 0.3f));

            PhysicalHand("LeftPhysicsHand", Hand.Left, leftTarget, teal, handLayer);
            PhysicalHand("RightPhysicsHand", Hand.Right, rightTarget, teal, handLayer);

            EditorSceneManager.SaveScene(scene, ScenePath);
            EditorBuildSettings.scenes = new[] { new EditorBuildSettingsScene(ScenePath, true) };
            AssetDatabase.SaveAssets();
            Debug.Log("[Kinetika] M1 test scene saved to " + ScenePath);
        }

        static Transform ControllerTarget(Transform parent, string name, Hand hand, Vector3 localPosition)
        {
            GameObject go = new GameObject(name);
            go.transform.SetParent(parent, false);
            go.transform.localPosition = localPosition;
            go.AddComponent<ControllerPoseDriver>().Configure(hand);
            return go.transform;
        }

        static void PhysicalHand(string name, Hand hand, Transform target, Material material, int layer)
        {
            GameObject root = new GameObject(name);
            root.transform.SetPositionAndRotation(target.position, target.rotation);
            SetLayer(root, layer);

            Rigidbody body = root.AddComponent<Rigidbody>();
            body.mass = 1f;
            body.useGravity = false;
            body.interpolation = RigidbodyInterpolation.Interpolate;
            body.collisionDetectionMode = CollisionDetectionMode.ContinuousSpeculative;

            BoxCollider palmCollider = root.AddComponent<BoxCollider>();
            palmCollider.size = HandSize;

            // TODO: placeholder visual, replaced by the segmented Mint hand (player_hand_palm + finger segments) in M3.
            GameObject visual = GameObject.CreatePrimitive(PrimitiveType.Cube);
            visual.name = "TODO_placeholder_hand_visual";
            Object.DestroyImmediate(visual.GetComponent<Collider>());
            visual.transform.SetParent(root.transform, false);
            visual.transform.localScale = HandSize;
            visual.GetComponent<MeshRenderer>().sharedMaterial = material;
            SetLayer(visual, layer);

            GameObject palm = new GameObject("Palm");
            palm.transform.SetParent(root.transform, false);
            float side = hand == Hand.Left ? 1f : -1f;
            palm.transform.localPosition = new Vector3(PalmOffset * side, 0f, 0.01f);
            SetLayer(palm, layer);

            root.AddComponent<PhysicsHand>().Configure(hand, target);
            root.AddComponent<HandGrabber>().Configure(palm.transform);
        }

        static GameObject Block(string name, Vector3 position, Vector3 size, Material material, int layer, bool isStatic, Transform parent)
        {
            GameObject go = GameObject.CreatePrimitive(PrimitiveType.Cube);
            go.name = name;
            if (parent != null)
            {
                go.transform.SetParent(parent, false);
            }
            go.transform.position = position;
            go.transform.localScale = size;
            go.GetComponent<MeshRenderer>().sharedMaterial = material;
            SetLayer(go, layer);
            if (isStatic)
            {
                GameObjectUtility.SetStaticEditorFlags(go, StaticEditorFlags.BatchingStatic | StaticEditorFlags.ContributeGI |
                                                           StaticEditorFlags.OccluderStatic | StaticEditorFlags.OccludeeStatic |
                                                           StaticEditorFlags.ReflectionProbeStatic);
            }
            return go;
        }

        static void MakeGrabbable(GameObject go, float mass, bool twoHanded)
        {
            Rigidbody body = go.AddComponent<Rigidbody>();
            body.mass = mass;
            body.interpolation = RigidbodyInterpolation.Interpolate;
            body.collisionDetectionMode = CollisionDetectionMode.ContinuousSpeculative;
            go.AddComponent<Grabbable>().TwoHanded = twoHanded;
        }

        static void SetLayer(GameObject go, int layer)
        {
            if (layer >= 0)
            {
                go.layer = layer;
            }
        }

        static Material PlaceholderMaterial(string name, string hex)
        {
            string path = $"{MaterialFolder}/{name}.mat";
            Material material = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (material != null)
            {
                return material;
            }
            Shader shader = Shader.Find("Universal Render Pipeline/Lit");
            if (shader == null)
            {
                Debug.LogWarning("[Kinetika] URP Lit shader not found; using Standard. Run the Quest configuration first.");
                shader = Shader.Find("Standard");
            }
            material = new Material(shader) { name = name };
            ColorUtility.TryParseHtmlString(hex, out Color color);
            material.color = color;
            material.enableInstancing = true;
            AssetDatabase.CreateAsset(material, path);
            return material;
        }

        static void EnsureFolder(string path)
        {
            if (AssetDatabase.IsValidFolder(path))
            {
                return;
            }
            string parent = System.IO.Path.GetDirectoryName(path)?.Replace('\\', '/');
            string leaf = System.IO.Path.GetFileName(path);
            if (!string.IsNullOrEmpty(parent) && !AssetDatabase.IsValidFolder(parent))
            {
                EnsureFolder(parent);
            }
            AssetDatabase.CreateFolder(parent, leaf);
        }
    }
}
