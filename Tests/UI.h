// Compiled only for automated UI checks, in a separate bundle.
- (void)webView:(WKWebView *)web didFinishNavigation:(WKNavigation *)navigation {
    _folder = [NSURL fileURLWithPath:NSProcessInfo.processInfo.environment[@"MODELS"]];
    [self checkStep:0];
}
- (void)checkStep:(int)step {
    NSArray *scripts=@[
        @"window.command('o')",
        @"document.querySelector('.card').click()",
        @"document.querySelector('#tabs button:nth-child(2)').click()",
        @"document.querySelector('#tabs button:last-child').click()",
        @"let c=document.querySelector('canvas'); for (let [type,x] of [['pointerdown',350],['pointermove',495],['pointerup',495]]) c.dispatchEvent(new PointerEvent(type,{clientX:x,clientY:220,pointerId:1,button:0,pointerType:'mouse'}))",
        @"document.querySelector('#back').click(); let s=document.querySelector('#search'); s.value='skadis'; s.dispatchEvent(new Event('input')); document.querySelector('.check').click()",
        @"document.querySelector('#trashMany').click()",
        @"document.querySelector('#select').click(); document.querySelector('nav button:nth-child(2)').click()"
    ];
    if (step>=scripts.count) { [NSApp terminate:nil]; return; }
    if (step==7 && _window.attachedSheet) {
        NSLog(@"Cancelling native confirmation");
        [_window endSheet:_window.attachedSheet returnCode:NSAlertSecondButtonReturn];
    }
    [_web evaluateJavaScript:scripts[step] completionHandler:^(id result,NSError *error) {
        if (error) NSLog(@"JS error %@",error);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            [self->_web evaluateJavaScript:@"[document.body.innerText.slice(0,400), document.querySelectorAll('.art img').length,document.querySelector('canvas')?.width || 0]" completionHandler:^(id r,NSError *e) {NSLog(@"%d %@ %@",step,r,e);}];
            [self->_web takeSnapshotWithConfiguration:nil completionHandler:^(NSImage *image,NSError *err) {
                NSString *path = [self->_folder.path stringByAppendingPathComponent:[NSString stringWithFormat:@"ui-%d.png",step]];
                NSLog(@"shot %@ %@",path,err);
                [[[NSBitmapImageRep imageRepWithData:image.TIFFRepresentation] representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:path atomically:YES];
                [self checkStep:step+1];
            }];
        });
    }];
}
