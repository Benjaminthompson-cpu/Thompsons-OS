#!/usr/bin/env python3
"""Build a native, opt-in Tolkara launcher for Thompson OS; no guest code bundled."""
import pathlib, sys
root = pathlib.Path(sys.argv[1]).resolve()
def once(s, a, b):
    if s.count(a) != 1: raise RuntimeError("Unexpected Tolkara source anchor: " + a[:120])
    return s.replace(a,b,1)
entry = root / "launcher/App/main.m"
s = entry.read_text()
# Host application owns UIApplication; do not invoke a second app lifecycle.
start = s.index("int main(int argc, char *argv[]) {")
s = s[:start]
s = once(s, 'static BOOL PreparedFromOutside(void) { return hd_may_run_unsigned_code() || ng_arena_reserved(); }',
    'static BOOL PreparedFromOutside(void) { return ng_arena_reserved(); }')
s = once(s, '- (void)libraryViewController:(TKLibraryViewController *)controller startApp:(TKApp *)app {\n    (void)controller;',
    '- (void)libraryViewController:(TKLibraryViewController *)controller startApp:(TKApp *)app {\n    (void)controller;\n    if(self.executionMode!=TKExecutionModeExternalJIT || !ng_arena_reserved()) { [self alert:@"Mac Apps requires prepared FlekJIT" message:@"Return to Thompson OS, restart with the Universal JIT script selected, and try again."]; return; }')
s += r'''
// Separate, one-shot Mac workspace. Guest startup owns the process; do not
// attempt to resume Linux/Windows after Mac guest code starts.
static AKHostSceneDelegate *thompsonsMac;
static UIWindow *thompsonsPreviousWindow;

@interface AKHostSceneDelegate (ThompsonsReturn)
- (void)thompsonsReturnToHost;
@end
@implementation AKHostSceneDelegate (ThompsonsReturn)
- (void)thompsonsReturnToHost {
    if (self.sessionUsed) return;
    self.window.hidden=YES;
    thompsonsPreviousWindow.hidden=NO;
    [thompsonsPreviousWindow makeKeyAndVisible];
}
@end

__attribute__((visibility("default"),used))
int thompsons_mac_prepare(void) {
    if (!CanStartApps()) return -1;
    if (ng_arena_reserved()) return 1;
    // Same documented developer-debugger protocol as upstream. Never request
    // executable memory when the debugger is absent.
    if (!hd_debugger_attached()) return 0;
    return ng_reserve_arena(NULL) ? 1 : 0;
}

__attribute__((visibility("default"),used))
int thompsons_mac_open(void *windowPointer) {
    UIWindow *previous=(__bridge UIWindow *)windowPointer;
    if (![NSThread isMainThread] || !previous.windowScene) return -1;
    if (thompsonsMac && thompsonsMac.sessionUsed) return -2;
    if (!ng_arena_reserved()) return -3;
    if (!thompsonsMac) {
        NSError *error=nil;
        if (![NSFileManager.defaultManager createDirectoryAtPath:TKDocumentsPath(@"")
                withIntermediateDirectories:YES attributes:nil error:&error]) return -4;
        AKHostSceneDelegate *host=[AKHostSceneDelegate new];
        host.executionMode=TKExecutionModeExternalJIT;
        host.executionModeSource=@"Thompson OS Mac Apps";
        host.uiSession=YES;
        host.window=[[UIWindow alloc] initWithWindowScene:previous.windowScene];
        host.library=OpenLibrary();
        host.libraryController=[[TKLibraryViewController alloc] initWithLibrary:host.library];
        host.libraryController.delegate=host;
        host.libraryController.title=@"Mac Apps";
        host.navigation=[[UINavigationController alloc] initWithRootViewController:host.libraryController];
        host.window.rootViewController=host.navigation;
        thompsonsMac=host;
        // Keep the library's diagnostics and add/import function. The mode
        // is intentionally fixed to External JIT for this embedded build.
        [host.libraryController loadViewIfNeeded];
        NSMutableArray *items=[host.libraryController.navigationItem.leftBarButtonItems mutableCopy] ?: [NSMutableArray array];
        if (items.count>1) [items removeObjectAtIndex:1];
        UIBarButtonItem *back=[[UIBarButtonItem alloc] initWithTitle:@"Thompsons OS"
            style:UIBarButtonItemStylePlain target:host action:@selector(thompsonsReturnToHost)];
        [items insertObject:back atIndex:0];
        host.libraryController.navigationItem.leftBarButtonItems=items;
    }
    thompsonsPreviousWindow=previous;
    previous.hidden=YES;
    [thompsonsMac.window makeKeyAndVisible];
    return 1;
}
'''
entry.write_text(s)
diagnostics = root / "launcher/App/Diagnostics.m"
s = diagnostics.read_text()
s = once(s, 'return [[NSHomeDirectory() stringByAppendingPathComponent:@"Documents"] stringByAppendingPathComponent:name];',
    'return [[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/MacApps"] stringByAppendingPathComponent:name];')
diagnostics.write_text(s)
library = root / "launcher/App/LibraryViewController.m"
s = library.read_text().replace("Files > On My iPad > Tolkara", "Files > On My iPhone > Thompsons OS > MacApps")
library.write_text(s)
print("Prepared Thompson OS Mac Apps bridge; no second UIApplication.")
