#import <WebKit/WebKit.h>
#import "Library.h"

typedef void (^Reply)(id, NSString *);
@interface Manager : NSObject <NSApplicationDelegate,WKScriptMessageHandlerWithReply,WKNavigationDelegate>
@end

@implementation Manager {
    NSWindow *_window;
    WKWebView *_web;
    NSURL *_folder;
    NSMutableDictionary<NSString *,ModelFile *> *_models;
    NSOperationQueue *_queue;
    BOOL _busy;
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    _queue = [NSOperationQueue new];
    _queue.maxConcurrentOperationCount = 3;
    _queue.qualityOfService = NSQualityOfServiceUserInitiated;
    _models = [NSMutableDictionary dictionary];
    NSMenu *main = [NSMenu new];
    for (NSString *title in @[@"3MF Manager",@"File",@"Edit",@"Window"]) {
        NSMenu *menu = [[NSMenu alloc] initWithTitle:title];
        [main addItemWithTitle:title action:nil keyEquivalent:@""].submenu = menu;
        if ([title isEqual:@"3MF Manager"]) {
            [menu addItemWithTitle:@"Hide 3MF Manager" action:@selector(hide:) keyEquivalent:@"h"];
            [menu addItemWithTitle:@"Quit 3MF Manager" action:@selector(terminate:) keyEquivalent:@"q"];
        } else if ([title isEqual:@"File"]) {
            for (NSString *item in @[@"Open Folder…",@"Refresh",@"Find",@"Move to Trash…"]) {
                NSString *key = @{@"Open Folder…":@"o",@"Refresh":@"r",@"Find":@"f",@"Move to Trash…":@"\x08"}[item];
                [menu addItemWithTitle:item action:@selector(command:) keyEquivalent:key].target = self;
            }
            [menu addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"];
        } else if ([title isEqual:@"Edit"]) {
            [menu addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
            [menu addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
            [menu addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
            [menu addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
        } else {
            [menu addItemWithTitle:@"Minimize" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
            [menu addItemWithTitle:@"Zoom" action:@selector(performZoom:) keyEquivalent:@""];
        }
    }
    NSApp.mainMenu = main;
    WKWebViewConfiguration *config = [WKWebViewConfiguration new];
    [config.userContentController addScriptMessageHandlerWithReply:self contentWorld:WKContentWorld.pageWorld name:@"manager"];
    _web = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:config];
    _web.navigationDelegate = self;
    _window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,1170,750)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    _window.title = @"3MF Manager";
    _window.releasedWhenClosed = NO;
    _window.contentMinSize = NSMakeSize(780,515);
    _window.contentView = _web;
    [_window center];
    [_window setFrameAutosaveName:@"Manager"];
    [_window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    NSURL *resources = NSBundle.mainBundle.resourceURL;
    [_web loadFileURL:[resources URLByAppendingPathComponent:@"index.html"] allowingReadAccessToURL:resources];
}
#ifdef UI_TEST
#include "../Tests/UI.h"
#endif
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app { return YES; }
- (void)command:(NSMenuItem *)item {
    [_web callAsyncJavaScript:@"window.command(key)" arguments:@{@"key":item.keyEquivalent}
        inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:nil];
}
- (void)webView:(WKWebView *)view decidePolicyForNavigationAction:(WKNavigationAction *)action
    decisionHandler:(void (^)(WKNavigationActionPolicy))decide {
    NSURL *index = [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"index.html"];
    decide([index.path isEqual:action.request.URL.path] && action.request.URL.isFileURL ?
        WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
}
- (void)scan:(NSURL *)url reply:(Reply)reply {
    _folder = url;
    [_models removeAllObjects];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSUInteger errors=0;
        NSArray *models=[ModelFile scan:url skipped:&errors];
        dispatch_async(dispatch_get_main_queue(),^{
            for (ModelFile *f in models) self->_models[f.identifier]=f;
            self->_busy=NO;
            reply(@{@"title":url.lastPathComponent,@"root":url.path,@"files":[models valueForKey:@"info"],
                @"errors":@(errors)},nil);
        });
    });
}
- (void)confirm:(NSArray *)ids reply:(Reply)reply {
    NSMutableArray *files=[NSMutableArray array], *paths=[NSMutableArray array];
    long long bytes=0;
    for (NSString *key in [NSOrderedSet orderedSetWithArray:ids]) {
        ModelFile *f=_models[key];
        if (!f) return reply(nil,@"Please refresh the folder.");
        [files addObject:f];
        [paths addObject:f.info[@"path"]];
        bytes += [f.info[@"size"] longLongValue];
    }
    if (!files.count) return reply(nil,@"Select a file first.");
    _busy=YES;
    NSAlert *alert=[NSAlert new];
    alert.messageText=files.count==1 ? @"Move this file to the Trash?" :
        [NSString stringWithFormat:@"Move %lu files to the Trash?",files.count];
    alert.informativeText=[NSString stringWithFormat:@"%@ in %@\nYou can restore these files from the Trash.",
        [NSByteCountFormatter stringFromByteCount:bytes countStyle:NSByteCountFormatterCountStyleFile],_folder.path];
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(0,0,350,MIN(155,26+files.count*20))];
    NSTextView *list=[[NSTextView alloc] initWithFrame:scroll.bounds];
    list.editable=NO;
    list.font=[NSFont systemFontOfSize:12];
    list.string=[paths componentsJoinedByString:@"\n"];
    scroll.documentView=list;
    scroll.hasVerticalScroller=YES;
    alert.accessoryView=scroll;
    NSButton *move=[alert addButtonWithTitle:@"Move to Trash"];
    move.hasDestructiveAction=YES;
    move.keyEquivalent=@"";
    [alert addButtonWithTitle:@"Cancel"].keyEquivalent=@"\033";
    [alert beginSheetModalForWindow:_window completionHandler:^(NSModalResponse response) {
        if (response!=NSAlertFirstButtonReturn) { self->_busy=NO; return reply(@{@"removed":@[]},nil); }
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
            NSMutableArray *removed=[NSMutableArray array], *errors=[NSMutableArray array];
            for (ModelFile *file in files) {
                NSError *error=nil;
                if ([file trash:&error]) [removed addObject:file.identifier];
                else [errors addObject:[NSString stringWithFormat:@"%@ — %@",file.info[@"path"],error.localizedDescription]];
            }
            dispatch_async(dispatch_get_main_queue(),^{
                [self->_models removeObjectsForKeys:removed];
                self->_busy=NO;
                reply(@{@"removed":removed,@"errors":errors},nil);
            });
        });
    }];
}
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message replyHandler:(Reply)reply {
    NSDictionary *m=message.body;
    if (!message.frameInfo.mainFrame || ![m isKindOfClass:NSDictionary.class]) return reply(nil,@"Invalid request");
    NSString *op=m[@"op"];
    if ([op isEqual:@"preview"] || [op isEqual:@"mesh"] || [op isEqual:@"reveal"]) {
        ModelFile *f=_models[m[@"id"]];
        if (!f) return reply(@{},nil);
        if ([op isEqual:@"reveal"]) {
            if (!f.isCurrent) return reply(nil,@"File changed. Refresh the folder.");
            [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[f.url]];
            return reply(@{},nil);
        }
        [_queue addOperationWithBlock:^{
            NSDictionary *data=[op isEqual:@"mesh"] ? [f mesh] : [f preview:[m[@"index"] intValue]];
            dispatch_async(dispatch_get_main_queue(),^{ reply(data,nil); });
        }];
        return;
    }
    if (_busy) return reply(nil,@"An operation is already in progress.");
    if ([op isEqual:@"trash"]) return [self confirm:m[@"ids"] reply:reply];
    if ([op isEqual:@"refresh"] && _folder) { _busy=YES; return [self scan:_folder reply:reply]; }
    if ([op isEqual:@"open"]) {
#ifdef UI_TEST
        return [self scan:_folder reply:reply];
#endif
        NSOpenPanel *panel=[NSOpenPanel openPanel];
        panel.canChooseDirectories=YES;
        panel.canChooseFiles=NO;
        panel.prompt=@"Choose Folder";
        if (_folder) panel.directoryURL=_folder;
        _busy=YES;
        [panel beginSheetModalForWindow:_window completionHandler:^(NSModalResponse response) {
            if (response==NSModalResponseOK) [self scan:panel.URL reply:reply];
            else { self->_busy=NO; reply(@{},nil); }
        }];
        return;
    }
    return reply(nil,@"Unknown action");
}
@end
int main() { @autoreleasepool {
    NSApplication *app=[NSApplication sharedApplication];
    Manager *delegate=[Manager new];
    app.delegate=delegate;
    [app run];
    return 0;
} }
