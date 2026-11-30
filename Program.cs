using System.Reflection;
using System.Globalization;
using System.Text;
using CsvHelper;
using IniParser;
using Mono.Cecil;
using Mono.Cecil.Cil;

internal static class Program
{
    private sealed record Literal(string ClassName, string MethodName, string Location, Instruction Instruction)
    {
        public string Text => (string)Instruction.Operand;
    }

    private static IEnumerable<TypeDefinition> Walk(IEnumerable<TypeDefinition> types)
    {
        foreach (var type in types)
        {
            yield return type;
            foreach (var nested in Walk(type.NestedTypes))
                yield return nested;
        }
    }

    private static IEnumerable<Literal> GetLiterals(ModuleDefinition module)
    {
        foreach (var type in Walk(module.Types))
        foreach (var method in type.Methods)
        {
            if (!method.HasBody)
                continue;
            var ordinal = 0;
            foreach (var instruction in method.Body.Instructions)
            {
                if (instruction.OpCode != OpCodes.Ldstr)
                    continue;
                ordinal++;
                if (instruction.Operand is string { Length: > 0 })
                    yield return new(type.Name, method.Name,
                        method.FullName + "#" + ordinal.ToString(CultureInfo.InvariantCulture), instruction);
            }
        }
    }

    private static void WriteSafely(string path, Action<string> write)
    {
        var temporary = Path.Combine(Path.GetDirectoryName(path)!, "." + Guid.NewGuid().ToString("N") + ".tmp");
        try
        {
            write(temporary);
            File.Move(temporary, path, overwrite: true);
        }
        finally
        {
            if (File.Exists(temporary))
                File.Delete(temporary);
        }
    }

    private static bool ContainsHan(string text)
    {
        foreach (var rune in text.EnumerateRunes())
        {
            if (rune.Value is >= 0x3400 and <= 0x4DBF or >= 0x4E00 and <= 0x9FFF
                or >= 0xF900 and <= 0xFAFF or >= 0x20000 and <= 0x2EE5F
                or >= 0x2F800 and <= 0x2FA1F or >= 0x30000 and <= 0x3347F)
                return true;
        }
        return false;
    }

    private static void Export(ModuleDefinition module, string path, bool hanOnly)
    {
        var count = 0;
        WriteSafely(path, temporary =>
        {
            // A BOM lets spreadsheet editors recognize Korean and Japanese text as UTF-8.
            using var csv = CsvWriter.ToFile(temporary, new CsvWriterOptions { WriteByteOrderMark = true });
            foreach (var header in new[] { "ClassName", "MethodName", "Text", "NewText", "Location" })
                csv.WriteField(header);
            csv.EndRecord();
            foreach (var literal in GetLiterals(module))
            {
                if (hanOnly && !ContainsHan(literal.Text))
                    continue;
                csv.WriteField(literal.ClassName);
                csv.WriteField(literal.MethodName);
                csv.WriteField(literal.Text);
                csv.WriteField("");
                csv.WriteField(literal.Location);
                csv.EndRecord();
                count++;
            }
        });
        Console.WriteLine($"Exported {count} strings to {path}");
    }

    private static Dictionary<Instruction, string> ReadChanges(ModuleDefinition module, string path)
    {
        using var reader = new StreamReader(path, new UTF8Encoding(false, true));
        using var csv = CsvReader.Create(reader, new CsvReaderOptions
        {
            Separator = ',',
            MalformedData = CsvMalformedDataHandling.Throw,
            FieldCountMismatch = CsvFieldCountHandling.Throw,
            MissingField = CsvMissingFieldHandling.Throw
        });
        var headers = csv.Headers;
        foreach (var name in new[] { "ClassName", "MethodName", "Text", "NewText" })
        {
            if (headers.Count(h => h == name) != 1)
                throw new InvalidDataException($"The CSV must contain exactly one '{name}' column.");
        }

        var locationColumns = headers.Count(h => h == "Location");
        if (locationColumns > 1)
            throw new InvalidDataException("The CSV contains more than one 'Location' column.");

        var literals = GetLiterals(module).ToArray();
        var byLocation = locationColumns == 1 ? literals.ToLookup(x => x.Location, StringComparer.Ordinal) : null;
        var byLegacyKey = locationColumns == 0 ? literals.ToLookup(x => (x.ClassName, x.MethodName, x.Text)) : null;
        var changes = new Dictionary<Instruction, string>();

        while (csv.Read())
        {
            var newText = csv.GetString("NewText")!;
            if (newText.Length == 0)
                continue;
            var original = csv.GetString("Text")!;
            if (original == newText)
                continue;
            var matches = byLocation is not null
                ? byLocation[csv.GetString("Location")!].Where(x => x.Text == original).Take(2).ToArray()
                : byLegacyKey![(csv.GetString("ClassName")!, csv.GetString("MethodName")!, original)].Take(2).ToArray();
            if (matches.Length != 1)
                throw new InvalidDataException($"CSV record {csv.RowNumber}: {(matches.Length == 0 ? "target not found or original string changed" : "target is ambiguous")}. Re-export from the original DLL.");
            var instruction = matches[0].Instruction;
            if (changes.TryGetValue(instruction, out var existing) && existing != newText)
                throw new InvalidDataException($"CSV record {csv.RowNumber}: conflicting translations for the same instruction.");
            changes[instruction] = newText;
        }

        return changes;
    }

    private static void Distinct(string a, string b)
    {
        if (string.Equals(a, b, OperatingSystem.IsWindows() ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal))
            throw new InvalidDataException($"Input and output must be separate files: {a}");
    }

    private static int Main(string[] args)
    {
        const string usage = """
            Usage:
              EditDllString -e [--config <config.ini>] [--han-only]
              EditDllString -i [--config <config.ini>] [--check]
              EditDllString --version

              --han-only  Export only strings containing Chinese characters or kanji.
              --check     Validate the CSV against the DLL without saving a file.
            """;
        if (args is ["-h" or "--help"])
        {
            Console.WriteLine(usage);
            return 0;
        }
        if (args is ["--version"])
        {
            var version = typeof(Program).Assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()!
                .InformationalVersion.Split('+')[0];
            Console.WriteLine(version);
            return 0;
        }
        int InvalidArguments()
        {
            Console.Error.WriteLine(usage);
            return 2;
        }

        var mode = args.FirstOrDefault()?.ToLowerInvariant();
        var export = mode is "-e" or "-export" or "--export";
        if (!export && mode is not ("-i" or "-import" or "--import"))
            return InvalidArguments();
        string? configArgument = null;
        var hanOnly = false;
        var check = false;
        for (var i = 1; i < args.Length; i++)
        {
            switch (args[i])
            {
                case "--config" when configArgument is null && i + 1 < args.Length &&
                                     !string.IsNullOrWhiteSpace(args[i + 1]) && !args[i + 1].StartsWith("--", StringComparison.Ordinal):
                    configArgument = args[++i];
                    break;
                case "--han-only" when export && !hanOnly:
                    hanOnly = true;
                    break;
                case "--check" when !export && !check:
                    check = true;
                    break;
                default:
                    return InvalidArguments();
            }
        }

        try
        {
            var config = Path.GetFullPath(configArgument ?? Path.Combine(AppContext.BaseDirectory, "config.ini"));
            var configDirectory = Path.GetDirectoryName(config)!;
            var paths = new FileIniDataParser().ReadFile(config)["Paths"];
            string? ConfigPath(string key, bool optional = false)
            {
                var value = paths?[key];
                if (!string.IsNullOrWhiteSpace(value))
                    return Path.GetFullPath(value, configDirectory);
                if (optional)
                    return null;
                throw new InvalidDataException($"Missing [Paths] {key} in {config}");
            }

            var target = ConfigPath("TARGET_DLL")!;
            var csv = ConfigPath("CSV_FILE")!;
            Distinct(target, csv);
            Distinct(config, csv);
            var output = export || check ? null : ConfigPath("EDITED_DLL");
            if (output is not null)
            {
                Distinct(target, output);
                Distinct(csv, output);
                Distinct(config, output);
            }

            using var resolver = new DefaultAssemblyResolver();
            resolver.AddSearchDirectory(Path.GetDirectoryName(target)!);
            if (ConfigPath("ASSEMBLY_DIR", optional: true) is { } assemblyDirectory)
                resolver.AddSearchDirectory(assemblyDirectory);
            using var assembly = AssemblyDefinition.ReadAssembly(target,
                new ReaderParameters { AssemblyResolver = resolver });

            if (export)
            {
                Export(assembly.MainModule, csv, hanOnly);
            }
            else
            {
                var changes = ReadChanges(assembly.MainModule, csv);
                var changed = changes.Count;
                if (changed == 0)
                {
                    Console.WriteLine("No translations applied; no DLL was written.");
                    return 0;
                }
                if (assembly.Name.HasPublicKey || assembly.MainModule.Attributes.HasFlag(ModuleAttributes.StrongNameSigned))
                    throw new InvalidDataException("This assembly has a strong name; writing it without re-signing is not supported.");
                if (!assembly.MainModule.Attributes.HasFlag(ModuleAttributes.ILOnly) || assembly.Modules.Count != 1)
                    throw new InvalidDataException("Import supports managed, IL-only, single-module assemblies.");
                if (check)
                {
                    Console.WriteLine($"Validated {changed} translations; no DLL was written.");
                    return 0;
                }
                foreach (var (instruction, newText) in changes)
                    instruction.Operand = newText;
                WriteSafely(output!, temporary => assembly.Write(temporary));
                Console.WriteLine($"Applied {changed} translations to {output}");
            }

            return 0;
        }
        catch (Exception exception)
        {
            Console.Error.WriteLine($"EditDllString: {exception.Message}");
            return 1;
        }
    }
}
