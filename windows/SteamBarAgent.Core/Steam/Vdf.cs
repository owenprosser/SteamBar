using System.Text;

namespace SteamBarAgent.Core.Steam;

/// <summary>A node in a Valve KeyValues (VDF/ACF) text document: either a string value or an ordered list of children.</summary>
public sealed class VdfNode
{
    private readonly List<KeyValuePair<string, VdfNode>> _children;

    private VdfNode(string? value, List<KeyValuePair<string, VdfNode>> children)
    {
        Value = value;
        _children = children;
    }

    public static VdfNode Leaf(string value) => new(value, []);

    public static VdfNode Object(List<KeyValuePair<string, VdfNode>> children) => new(null, children);

    /// <summary>The string value, or null for an object node.</summary>
    public string? Value { get; }

    public bool IsObject => Value is null;

    /// <summary>Children in document order (empty for a value node).</summary>
    public IReadOnlyList<KeyValuePair<string, VdfNode>> Children => _children;

    /// <summary>First child with this key (case-insensitive, as Steam treats keys), or null.</summary>
    public VdfNode? this[string key]
    {
        get
        {
            foreach (var child in _children)
            {
                if (string.Equals(child.Key, key, StringComparison.OrdinalIgnoreCase))
                {
                    return child.Value;
                }
            }
            return null;
        }
    }

    /// <summary>Follows a path of keys, e.g. <c>node.Path("Software", "Valve", "Steam")</c>.</summary>
    public VdfNode? Path(params string[] keys)
    {
        VdfNode? node = this;
        foreach (var key in keys)
        {
            node = node?[key];
        }
        return node;
    }

    /// <summary>The value of child <paramref name="key"/> as a long, or null if missing or not a number.</summary>
    public long? GetLong(string key) =>
        long.TryParse(this[key]?.Value, System.Globalization.NumberStyles.Integer,
            System.Globalization.CultureInfo.InvariantCulture, out var number) ? number : null;
}

/// <summary>Parser for Valve's text KeyValues format (libraryfolders.vdf, appmanifest_*.acf, localconfig.vdf, loginusers.vdf).</summary>
public static class Vdf
{
    /// <summary>Maximum number of nested <c>{ }</c> blocks accepted; deeper input is rejected instead of overflowing the stack.</summary>
    public const int MaxNestingDepth = 64;

    /// <summary>Parses a document; the returned root is an object node holding the top-level key(s).</summary>
    /// <exception cref="FormatException">Unbalanced braces, an unterminated string, a key without a value or nesting deeper than <see cref="MaxNestingDepth"/>.</exception>
    public static VdfNode Parse(string text)
    {
        var position = 0;
        var root = ParseObject(text, ref position, topLevel: true, depth: 0);
        return root;
    }

    /// <summary>
    /// Reads and parses a file. Opens it with read/write/delete sharing so Steam can keep writing it.
    /// Throws IOException if the file is missing or unreadable.
    /// </summary>
    public static VdfNode ParseFile(string path)
    {
        using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
        using var reader = new StreamReader(stream, Encoding.UTF8, detectEncodingFromByteOrderMarks: true);
        return Parse(reader.ReadToEnd());
    }

    private static VdfNode ParseObject(string text, ref int position, bool topLevel, int depth)
    {
        if (depth > MaxNestingDepth)
        {
            throw new FormatException($"VDF nesting too deep at offset {position}.");
        }
        var children = new List<KeyValuePair<string, VdfNode>>();
        while (true)
        {
            var token = NextToken(text, ref position);
            if (token is null)
            {
                if (topLevel)
                {
                    return VdfNode.Object(children);
                }
                throw new FormatException("Unexpected end of document: missing '}'.");
            }
            if (token.Value.Kind == TokenKind.CloseBrace)
            {
                if (topLevel)
                {
                    throw new FormatException($"Unexpected '}}' at offset {position - 1}.");
                }
                return VdfNode.Object(children);
            }
            if (token.Value.Kind == TokenKind.OpenBrace)
            {
                throw new FormatException($"Unexpected '{{' at offset {position - 1}: expected a key.");
            }
            var key = token.Value.Text;
            var next = NextToken(text, ref position)
                ?? throw new FormatException($"Key \"{key}\" has no value.");
            VdfNode value = next.Kind switch
            {
                TokenKind.OpenBrace => ParseObject(text, ref position, topLevel: false, depth: depth + 1),
                TokenKind.String => VdfNode.Leaf(next.Text),
                _ => throw new FormatException($"Key \"{key}\" is followed by '}}'."),
            };
            SkipConditional(text, ref position);
            children.Add(new KeyValuePair<string, VdfNode>(key, value));
        }
    }

    private enum TokenKind { String, OpenBrace, CloseBrace }

    private readonly record struct Token(TokenKind Kind, string Text);

    private static Token? NextToken(string text, ref int position)
    {
        SkipWhitespaceAndComments(text, ref position);
        if (position >= text.Length)
        {
            return null;
        }
        var c = text[position];
        switch (c)
        {
            case '{':
                position++;
                return new Token(TokenKind.OpenBrace, "{");
            case '}':
                position++;
                return new Token(TokenKind.CloseBrace, "}");
            case '"':
                return new Token(TokenKind.String, ReadQuoted(text, ref position));
            default:
                return new Token(TokenKind.String, ReadBare(text, ref position));
        }
    }

    private static void SkipWhitespaceAndComments(string text, ref int position)
    {
        while (position < text.Length)
        {
            if (char.IsWhiteSpace(text[position]) || text[position] == '\uFEFF')
            {
                position++;
            }
            else if (text[position] == '/' && position + 1 < text.Length && text[position + 1] == '/')
            {
                while (position < text.Length && text[position] != '\n')
                {
                    position++;
                }
            }
            else
            {
                return;
            }
        }
    }

    /// <summary>Skips a platform conditional such as <c>[$WIN32]</c> after a value.</summary>
    private static void SkipConditional(string text, ref int position)
    {
        var probe = position;
        while (probe < text.Length && text[probe] is ' ' or '\t')
        {
            probe++;
        }
        if (probe < text.Length && text[probe] == '[')
        {
            var end = text.IndexOf(']', probe);
            if (end < 0)
            {
                throw new FormatException($"Unterminated conditional at offset {probe}.");
            }
            position = end + 1;
        }
    }

    private static string ReadQuoted(string text, ref int position)
    {
        var start = position;
        position++; // opening quote
        var builder = new StringBuilder();
        while (position < text.Length)
        {
            var c = text[position++];
            if (c == '"')
            {
                return builder.ToString();
            }
            if (c == '\\' && position < text.Length)
            {
                var escaped = text[position++];
                builder.Append(escaped switch
                {
                    'n' => '\n',
                    't' => '\t',
                    _ => escaped, // \\ and \" (and anything else) map to the character itself
                });
                continue;
            }
            builder.Append(c);
        }
        throw new FormatException($"Unterminated string starting at offset {start}.");
    }

    private static string ReadBare(string text, ref int position)
    {
        var start = position;
        while (position < text.Length && !char.IsWhiteSpace(text[position]) && text[position] is not ('{' or '}' or '"'))
        {
            position++;
        }
        return text[start..position];
    }
}
