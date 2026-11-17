using System.Globalization;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace SteamBarAgent.Core.Config;

/// <summary>
/// Writes an int as a hex string ("0x0F", "0xB35B") so config.json matches how the values are
/// written everywhere else; reads a JSON number, a decimal string or a "0x"-prefixed hex string.
/// </summary>
public sealed class HexNumberConverter : JsonConverter<int>
{
    public override int Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
    {
        if (reader.TokenType == JsonTokenType.Number)
        {
            if (reader.TryGetInt32(out var number))
            {
                return number;
            }
            throw new JsonException("Expected a whole number that fits in 32 bits.");
        }
        if (reader.TokenType == JsonTokenType.String && TryParse(reader.GetString(), out var value))
        {
            return value;
        }
        throw new JsonException("Expected a number such as 15 or \"0x0F\".");
    }

    public override void Write(Utf8JsonWriter writer, int value, JsonSerializerOptions options)
    {
        writer.WriteStringValue(Format(value));
    }

    public static string Format(int value) =>
        "0x" + value.ToString(value is >= 0 and <= 0xFF ? "X2" : "X4", CultureInfo.InvariantCulture);

    public static bool TryParse(string? text, out int value)
    {
        text = text?.Trim();
        if (text is { Length: > 2 } && text.StartsWith("0x", StringComparison.OrdinalIgnoreCase))
        {
            return int.TryParse(text.AsSpan(2), NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out value);
        }
        return int.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out value);
    }
}
