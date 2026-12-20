using System;
using System.Globalization;
using System.Reflection;
using System.Text;
using UnityEngine;

namespace SilksongTrainer;

/// <summary>
/// Read-only live player position for the interactive map. Hero coordinates
/// are local to the current room scene; the game's own GameMap.GetMapPosition
/// (also used for the in-game compass icon) converts them into Game_Map_Hornet
/// coordinates. The isolated Sea of Sorrow panels are shifted on the Flutter
/// side using the map layout metadata.
/// </summary>
public static class PlayerPosition
{
    // GetMapPosition returns coordinates in Game_Map_Hornet's child-local
    // space. The prefab's own root transform sits at this fixed offset in the
    // raw map coordinate system used by map.webp; at runtime GameMap moves
    // and scales the root for map panning, so map.transform.position cannot
    // be used here. Extracted from maps_assets_all.bundle (root localPosition).
    private const float MapPrefabOriginX = -394.048004f;
    private const float MapPrefabOriginY = 66.755524f;

    private static bool _reflectionChecked;
    private static bool _reflectionReady;
    private static bool _warned;

    private static FieldInfo _currentSceneField;
    private static FieldInfo _currentSceneObjField;
    private static FieldInfo _currentScenePosField;
    private static FieldInfo _currentSceneSizeField;
    private static MethodInfo _getMapPositionMethod;

    public static string BuildJson()
    {
        bool inGame = false;
        bool transitioning = false;
        string scene = string.Empty;

        try
        {
            GameManager gm = GameManager.SilentInstance;
            if (gm != null)
            {
                scene = gm.GetSceneNameString() ?? string.Empty;
                transitioning = gm.IsInSceneTransition;
            }

            inGame = PlayerData.HasInstance &&
                     PlayerData.instance != null &&
                     HeroController.instance != null;
        }
        catch
        {
            inGame = false;
        }

        if (!inGame || transitioning)
        {
            return BuildResponse(
                inGame, false, transitioning, scene,
                string.Empty, string.Empty,
                0f, 0f, 0f, 0f, false);
        }

        float heroX = 0f;
        float heroY = 0f;
        float mapX = 0f;
        float mapY = 0f;
        string room = string.Empty;
        string group = string.Empty;
        bool available = false;
        bool mapValid = false;

        try
        {
            GameManager gm = GameManager.SilentInstance;
            HeroController hero = HeroController.instance;
            if (gm != null && hero != null)
            {
                Vector3 pos = hero.transform.position;
                heroX = pos.x;
                heroY = pos.y;
                available = true;

                GameMap map = gm.gameMap;
                if (map != null && EnsureReflection())
                {
                    // Refresh currentScene/currentSceneSize exactly as the game
                    // does when opening its map, then reuse GetMapPosition.
                    map.UpdateCurrentScene();

                    GameMapScene currentScene = _currentSceneField.GetValue(map) as GameMapScene;
                    GameObject sceneObj = _currentSceneObjField.GetValue(map) as GameObject;
                    Vector2 scenePos = (Vector2)_currentScenePosField.GetValue(map);
                    Vector2 sceneSize = (Vector2)_currentSceneSizeField.GetValue(map);

                    if (sceneObj != null)
                    {
                        room = currentScene != null ? currentScene.name : sceneObj.name;
                        group = FindIsolatedGroup(sceneObj);
                        object result = _getMapPositionMethod.Invoke(
                            map,
                            new object[]
                            {
                                new Vector2(heroX, heroY),
                                currentScene,
                                sceneObj,
                                scenePos,
                                sceneSize,
                            });
                        if (result is Vector2 mapped)
                        {
                            mapX = mapped.x + MapPrefabOriginX;
                            mapY = mapped.y + MapPrefabOriginY;
                            mapValid = true;
                        }
                    }
                    else if (currentScene != null)
                    {
                        room = currentScene.name;
                    }
                }
            }
        }
        catch (Exception e)
        {
            WarnOnce(e);
        }

        return BuildResponse(
            true, available, false, scene, room, group,
            heroX, heroY, mapX, mapY, mapValid);
    }

    private static bool EnsureReflection()
    {
        if (_reflectionChecked)
        {
            return _reflectionReady;
        }

        _reflectionChecked = true;
        try
        {
            const BindingFlags flags = BindingFlags.Instance | BindingFlags.NonPublic;
            Type type = typeof(GameMap);
            _currentSceneField = type.GetField("currentScene", flags);
            _currentSceneObjField = type.GetField("currentSceneObj", flags);
            _currentScenePosField = type.GetField("currentScenePos", flags);
            _currentSceneSizeField = type.GetField("currentSceneSize", flags);
            _getMapPositionMethod = type.GetMethod(
                "GetMapPosition",
                BindingFlags.Instance | BindingFlags.NonPublic,
                null,
                new[]
                {
                    typeof(Vector2),
                    typeof(GameMapScene),
                    typeof(GameObject),
                    typeof(Vector2),
                    typeof(Vector2),
                },
                null);

            _reflectionReady =
                _currentSceneField != null &&
                _currentSceneObjField != null &&
                _currentScenePosField != null &&
                _currentSceneSizeField != null &&
                _getMapPositionMethod != null;
        }
        catch (Exception e)
        {
            _reflectionReady = false;
            WarnOnce(e);
        }

        if (!_reflectionReady)
        {
            WarnOnce(new MissingMemberException("GameMap map-position members not found"));
        }

        return _reflectionReady;
    }

    private static string FindIsolatedGroup(GameObject sceneObj)
    {
        try
        {
            Transform parent = sceneObj.transform.parent;
            while (parent != null)
            {
                if (parent.GetComponent<GameMapIsolatedSceneGroup>() != null)
                {
                    return parent.name;
                }

                parent = parent.parent;
            }
        }
        catch
        {
            // group is optional; coordinates still work for the base map
        }

        return string.Empty;
    }

    private static void WarnOnce(Exception e)
    {
        if (_warned)
        {
            return;
        }

        _warned = true;
        TrainerPlugin.Log?.LogWarning("Player position unavailable: " + e.Message);
    }

    private static string BuildResponse(
        bool inGame,
        bool available,
        bool transitioning,
        string scene,
        string room,
        string group,
        float heroX,
        float heroY,
        float mapX,
        float mapY,
        bool mapValid)
    {
        var sb = new StringBuilder(256);
        sb.Append("{\"ok\":true");
        sb.Append(",\"inGame\":").Append(inGame ? "true" : "false");
        sb.Append(",\"available\":").Append(available ? "true" : "false");
        sb.Append(",\"transitioning\":").Append(transitioning ? "true" : "false");
        sb.Append(",\"scene\":").Append(Snapshot.Quote(scene ?? string.Empty));
        sb.Append(",\"room\":").Append(Snapshot.Quote(room ?? string.Empty));
        sb.Append(",\"group\":").Append(Snapshot.Quote(group ?? string.Empty));
        sb.Append(",\"x\":").Append(FormatFloat(heroX));
        sb.Append(",\"y\":").Append(FormatFloat(heroY));
        sb.Append(",\"mapX\":").Append(FormatFloat(mapX));
        sb.Append(",\"mapY\":").Append(FormatFloat(mapY));
        sb.Append(",\"mapValid\":").Append(mapValid ? "true" : "false");
        sb.Append('}');
        return sb.ToString();
    }

    private static string FormatFloat(float value)
    {
        if (float.IsNaN(value) || float.IsInfinity(value))
        {
            return "0";
        }

        return value.ToString("0.####", CultureInfo.InvariantCulture);
    }
}
