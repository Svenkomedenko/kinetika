using Kinetika.Core;
using UnityEditor;
using UnityEngine;

namespace Kinetika.EditorTools
{
    /// <summary>Writes the project layers (see <see cref="KinetikaLayers"/>) into the TagManager.</summary>
    public static class LayerSetup
    {
        [MenuItem("Kinetika/Setup/Ensure layers")]
        public static void EnsureLayers()
        {
            Object[] assets = AssetDatabase.LoadAllAssetsAtPath("ProjectSettings/TagManager.asset");
            if (assets == null || assets.Length == 0)
            {
                Debug.LogError("[Kinetika] TagManager.asset not found.");
                return;
            }

            SerializedObject tagManager = new SerializedObject(assets[0]);
            SerializedProperty layers = tagManager.FindProperty("layers");
            for (int i = 0; i < KinetikaLayers.UserLayers.Length; i++)
            {
                int index = KinetikaLayers.FirstUserLayer + i;
                SerializedProperty layer = layers.GetArrayElementAtIndex(index);
                string wanted = KinetikaLayers.UserLayers[i];
                if (string.IsNullOrEmpty(layer.stringValue))
                {
                    layer.stringValue = wanted;
                }
                else if (layer.stringValue != wanted)
                {
                    Debug.LogWarning($"[Kinetika] Layer {index} is '{layer.stringValue}', expected '{wanted}'. Left unchanged.");
                }
            }
            tagManager.ApplyModifiedPropertiesWithoutUndo();
            AssetDatabase.SaveAssets();
            Debug.Log("[Kinetika] Layers ensured.");
        }
    }
}
