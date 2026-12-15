#if UNITY_EDITOR
using System.IO;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.SceneManagement;
using DejAra;

public static class DejAraBuild
{
    public static void BuildAndroid()
    {
        EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
        var root = new GameObject("DejAraBootstrap");
        root.AddComponent<DejAraBootstrap>();
        const string scenePath = "Assets/Scenes/DejAra.unity";
        Directory.CreateDirectory("Assets/Scenes");
        EditorSceneManager.SaveScene(SceneManager.GetActiveScene(), scenePath);

        PlayerSettings.productName = "DejAra";
        PlayerSettings.companyName = "DejAra Studio";
        PlayerSettings.SetApplicationIdentifier(BuildTargetGroup.Android, "com.dejara.game");
        PlayerSettings.defaultInterfaceOrientation = UIOrientation.Portrait;
        PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
        PlayerSettings.SetScriptingBackend(BuildTargetGroup.Android, ScriptingImplementation.IL2CPP);
        PlayerSettings.stripEngineCode = true;
        EditorUserBuildSettings.buildAppBundle = false;

        var options = new BuildPlayerOptions
        {
            scenes = new[] { scenePath },
            locationPathName = "Build/DejAra-Android.apk",
            target = BuildTarget.Android,
            options = BuildOptions.None
        };
        Directory.CreateDirectory("Build");
        BuildReport report = BuildPipeline.BuildPlayer(options);
        if (report.summary.result != BuildResult.Succeeded)
            throw new System.Exception("Android build failed: " + report.summary.result);
        Debug.Log("DejAra APK created: " + options.locationPathName);
    }
}
#endif
