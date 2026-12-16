using System;
using System.Collections.Generic;
using System.Globalization;
using System.Reflection;
using System.Text;

namespace SilksongTrainer;

/// <summary>
/// Read-only PlayerData field access and crest unlock state, used by the map
/// page to mark collectables that have exact per-location game state.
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
