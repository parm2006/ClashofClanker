fn main() {
    #[cfg(target_os = "windows")]
    {
        let mut res = winresource::WindowsResource::new();
        res.set("ProductName", "Clash of Clanker");
        res.set("FileDescription", "Clash of Clanker Vision Engine");
        res.set("CompanyName", "parm2006");
        res.set("LegalCopyright", "Copyright (C) parm2006 (GNU GPL v3)");
        res.set("OriginalFilename", "vision_hook.exe");
        res.set("InternalName", "vision_hook");
        res.set("FileVersion", "3.0.12.0");
        res.set("ProductVersion", "3.0.12");
        res.compile().expect("Failed to compile Windows resources for vision_hook.exe");
    }
}
