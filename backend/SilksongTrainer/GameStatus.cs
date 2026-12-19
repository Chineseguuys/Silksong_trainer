using System;
using System.Collections.Generic;
using System.Globalization;
using System.Reflection;
using System.Text;
using UnityEngine;

namespace SilksongTrainer;

/// <summary>
/// Read-only PlayerData field access, per-scene persistent bools and crest
/// unlock state, used by the map page to mark collectables that have exact
/// per-location game state.
/// </summary>
public static class GameStatus
{
    private static readonly Dictionary<string, MemberInfo> MemberCache =
        new Dictionary<string, MemberInfo>(StringComparer.Ordinal);

    public static string BuildPdJson(string fieldsCsv)
    {
        var sb = new StringBuilder(256);
        sb.Append("{\"ok\":true");

        if (!PlayerData.HasInstance || PlayerData.instance == null)
        {
            sb.Append(",\"inGame\":false,\"values\":{}}");
            return sb.ToString();
        }

        PlayerData pd = PlayerData.instance;
        sb.Append(",\"inGame\":true,\"values\":{");
        var seen = new HashSet<string>(StringComparer.Ordinal);
        bool first = true;

        if (!string.IsNullOrEmpty(fieldsCsv))
        {
            foreach (string raw in fieldsCsv.Split(','))
            {
                string name = raw.Trim();
                if (name.Length == 0 || !IsValidName(name) || !seen.Add(name))
                {
                    continue;
                }

                object value;
                try
                {
                    value = ReadMember(pd, name);
                }
                catch
                {
                    continue;
                }

                if (value == null)
                {
                    continue;
                }

                if (!first)
                {
                    sb.Append(',');
                }

                first = false;
                sb.Append(Snapshot.Quote(name)).Append(':');
                AppendValue(sb, value);
            }
        }

        sb.Append("}}");
        return sb.ToString();
    }

    /// <summary>
    /// Read saved per-scene persistent bools (SceneData.PersistentBools) for
    /// keys passed as "SceneName|PersistentID" pairs. Each PersistentBoolItem
    /// stores its collected/activated state under (scene, object name); heart
    /// piece pickups use this for their exact per-location state.
    /// Returns { values: { scene: { id: bool } } }; requested keys missing
    /// from the save data default to false.
    /// </summary>
    public static string BuildPersistentBoolsJson(string keysCsv)
    {
        var sb = new StringBuilder(512);
        sb.Append("{\"ok\":true");

        if (!PlayerData.HasInstance || PlayerData.instance == null)
        {
            sb.Append(",\"inGame\":false,\"values\":{}}");
            return sb.ToString();
        }

        var requested = new Dictionary<string, List<string>>(StringComparer.Ordinal);
        if (!string.IsNullOrEmpty(keysCsv))
        {
            foreach (string raw in keysCsv.Split(','))
            {
                string entry = raw.Trim();
                int sep = entry.IndexOf('|');
                if (sep <= 0 || sep >= entry.Length - 1)
                {
                    continue;
                }

                string scene = entry.Substring(0, sep).Trim();
                string id = entry.Substring(sep + 1).Trim();
                if (scene.Length == 0 || id.Length == 0 || scene.Length > 128 || id.Length > 128)
                {
                    continue;
                }

                if (!requested.TryGetValue(scene, out List<string> ids))
                {
                    ids = new List<string>();
                    requested[scene] = ids;
                }

                if (!ids.Contains(id))
                {
                    ids.Add(id);
                }
            }
        }

        SceneData sceneData = null;
        try
        {
            sceneData = SceneData.instance;
        }
        catch
        {
            // keep null and report every requested key as false
        }

        sb.Append(",\"inGame\":true,\"values\":{");
        bool firstScene = true;
        foreach (KeyValuePair<string, List<string>> pair in requested)
        {
            if (!firstScene)
            {
                sb.Append(',');
            }

            firstScene = false;
            sb.Append(Snapshot.Quote(pair.Key)).Append(":{");
            bool firstId = true;
            foreach (string id in pair.Value)
            {
                bool value = false;
                try
                {
                    if (sceneData != null &&
                        sceneData.PersistentBools.TryGetValue(pair.Key, id, out PersistentItemData<bool> itemData) &&
                        itemData != null)
                    {
                        value = itemData.Value;
                    }
                }
                catch
                {
                    // leave false
                }

                if (!firstId)
                {
                    sb.Append(',');
                }

                firstId = false;
                sb.Append(Snapshot.Quote(id)).Append(':').Append(value ? "true" : "false");
            }

            sb.Append('}');
        }

        sb.Append("}}");
        return sb.ToString();
    }

    /// <summary>
    /// Per-relic collected state from PlayerData.Relics. Each CollectableRelic
    /// stores its own IsCollected/IsDeposited flag keyed by asset name; map
    /// items match those names after stripping punctuation.
    /// </summary>
    public static string BuildRelicsJson()
    {
        var sb = new StringBuilder(512);
        sb.Append("{\"ok\":true");

        if (!PlayerData.HasInstance || PlayerData.instance == null)
        {
            sb.Append(",\"inGame\":false,\"relics\":[]}");
            return sb.ToString();
        }

        sb.Append(",\"inGame\":true,\"relics\":[");
        bool first = true;
        try
        {
            CollectableRelicsData relics = PlayerData.instance.Relics;
            var names = new HashSet<string>(StringComparer.Ordinal);
            try
            {
                // Enumerate every relic asset so uncollected ones are returned as false too.
                IReadOnlyList<CollectableRelic> allRelics = CollectableRelicManager.GetAllRelics();
                if (allRelics != null)
                {
                    foreach (CollectableRelic relic in allRelics)
                    {
                        if (relic != null && !string.IsNullOrEmpty(relic.name))
                        {
                            names.Add(relic.name);
                        }
                    }
                }
            }
            catch
            {
                // manager not present; fall back to loaded assets / saved names below
            }

            try
            {
                foreach (CollectableRelic relic in Resources.FindObjectsOfTypeAll<CollectableRelic>())
                {
                    if (relic != null && !string.IsNullOrEmpty(relic.name))
                    {
                        names.Add(relic.name);
                    }
                }
            }
            catch
            {
                // ignore asset scan failure
            }

            if (relics != null)
            {
                foreach (string name in relics.GetValidNames())
                {
                    if (!string.IsNullOrEmpty(name))
                    {
                        names.Add(name);
                    }
                }
            }

            var sorted = new List<string>(names);
            sorted.Sort(StringComparer.Ordinal);
            foreach (string name in sorted)
            {
                CollectableRelicsData.Data data = relics != null ? relics.GetData(name) : default(CollectableRelicsData.Data);
                if (!first)
                {
                    sb.Append(',');
                }

                first = false;
                sb.Append('{');
                sb.Append("\"name\":").Append(Snapshot.Quote(name));
                sb.Append(",\"collected\":").Append(data.IsCollected || data.IsDeposited ? "true" : "false");
                sb.Append(",\"deposited\":").Append(data.IsDeposited ? "true" : "false");
                sb.Append('}');
            }
        }
        catch (Exception e)
        {
            TrainerPlugin.Log?.LogWarning("Relic enumeration failed: " + e.Message);
        }

        sb.Append("]}");
        return sb.ToString();
    }

    public static string BuildCrestsJson()
    {
        var sb = new StringBuilder(1024);
        sb.Append("{\"ok\":true,\"crests\":[");

        List<ToolCrest> crests = null;
        try
        {
            crests = ToolItemManager.GetAllCrests();
        }
        catch (Exception e)
        {
            TrainerPlugin.Log?.LogWarning("Crest enumeration failed: " + e.Message);
        }

        if (crests != null)
        {
            bool first = true;
            foreach (ToolCrest crest in crests)
            {
                if (crest == null)
                {
                    continue;
                }

                string name = crest.name ?? string.Empty;
                string display = name;
                try
                {
                    string localized = crest.DisplayName.ToString();
                    if (!string.IsNullOrEmpty(localized) &&
                        !localized.StartsWith("!!", StringComparison.Ordinal))
                    {
                        display = Tools.CleanRichText(localized);
                    }
                }
                catch
                {
                    // keep internal name
                }

                bool unlocked = false;
                bool upgradedUnlocked = false;
                bool baseVersion = true;
                bool hidden = false;
                try { unlocked = crest.IsUnlocked; } catch { }
                try { upgradedUnlocked = crest.IsUpgradedVersionUnlocked; } catch { }
                try { baseVersion = crest.IsBaseVersion; } catch { }
                try { hidden = crest.IsHidden; } catch { }

                if (!first)
                {
                    sb.Append(',');
                }

                first = false;
                sb.Append('{');
                sb.Append("\"name\":").Append(Snapshot.Quote(name));
                sb.Append(",\"display\":").Append(Snapshot.Quote(display));
                sb.Append(",\"unlocked\":").Append(unlocked ? "true" : "false");
                sb.Append(",\"upgradedUnlocked\":").Append(upgradedUnlocked ? "true" : "false");
                sb.Append(",\"baseVersion\":").Append(baseVersion ? "true" : "false");
                sb.Append(",\"hidden\":").Append(hidden ? "true" : "false");
                sb.Append('}');
            }
        }

        sb.Append("]}");
        return sb.ToString();
    }

    private static bool IsValidName(string name)
    {
        if (name.Length == 0 || name.Length > 128)
        {
            return false;
        }

        char first = name[0];
        if (!(char.IsLetter(first) || first == '_'))
        {
            return false;
        }

        for (int i = 1; i < name.Length; i++)
        {
            char c = name[i];
            if (!(char.IsLetterOrDigit(c) || c == '_'))
            {
                return false;
            }
        }

        return true;
    }

    private static object ReadMember(PlayerData pd, string name)
    {
        if (!MemberCache.TryGetValue(name, out MemberInfo member))
        {
            Type type = typeof(PlayerData);
            member = type.GetField(name, BindingFlags.Instance | BindingFlags.Public);
            if (member == null)
            {
                PropertyInfo property = type.GetProperty(
                    name, BindingFlags.Instance | BindingFlags.Public);
                if (property != null && property.CanRead && property.GetIndexParameters().Length == 0)
                {
                    member = property;
                }
            }

            MemberCache[name] = member;
        }

        if (member is FieldInfo field)
        {
            return field.GetValue(pd);
        }

        if (member is PropertyInfo prop)
        {
            return prop.GetValue(pd);
        }

        return null;
    }

    private static void AppendValue(StringBuilder sb, object value)
    {
        switch (value)
        {
            case bool b:
                sb.Append(b ? "true" : "false");
                break;
            case int i:
                sb.Append(i.ToString(CultureInfo.InvariantCulture));
                break;
            case long l:
                sb.Append(l.ToString(CultureInfo.InvariantCulture));
                break;
            case float f:
                sb.Append(f.ToString("R", CultureInfo.InvariantCulture));
                break;
            case double d:
                sb.Append(d.ToString("R", CultureInfo.InvariantCulture));
                break;
            case string s:
                sb.Append(Snapshot.Quote(s));
                break;
            default:
                sb.Append(Snapshot.Quote(value.ToString()));
                break;
        }
    }
}
