// Read-only UMT script: exports every frame of the sprites named in the SPRITES environment variable (comma-separated)
// as <name>_<frame>.png into the folder in OUT_DIR. Nothing is written back to data.win (run with "load", no -o).
// Example (PowerShell):
//   $env:SPRITES = 'sShopPicker_Wall'; $env:OUT_DIR = 'C:\some\folder'
//   UndertaleModCli.exe load game\data.win.VANILLA -s scripts\export_sprite_frames.csx
using UndertaleModLib.Util;
string outDir = Environment.GetEnvironmentVariable("OUT_DIR");
string[] names = (Environment.GetEnvironmentVariable("SPRITES") ?? "").Split(',');
Directory.CreateDirectory(outDir);
using (TextureWorker worker = new TextureWorker())
{
    foreach (var n in names)
    {
        var s = Data.Sprites.ByName(n.Trim());
        if (s == null) { Console.WriteLine("no sprite " + n); continue; }
        for (int i = 0; i < s.Textures.Count; i++)
        {
            if (s.Textures[i]?.Texture == null) continue;
            worker.ExportAsPNG(s.Textures[i].Texture, Path.Combine(outDir, s.Name.Content + "_" + i + ".png"), null, true);
        }
    }
}
