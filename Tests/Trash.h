static void checkTrash() {
    NSFileManager *fm=NSFileManager.defaultManager;
    NSURL *dir=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
    assert([fm createDirectoryAtURL:dir withIntermediateDirectories:NO attributes:nil error:nil]);
    NSURL *item=[dir URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingString:@".3MF"]];
    assert([@"fixture" writeToURL:item atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    assert([fm createSymbolicLinkAtURL:[dir URLByAppendingPathComponent:@"link.3mf"] withDestinationURL:item error:nil]);
    NSUInteger errors=0;
    auto files=[ModelFile scan:dir skipped:&errors];
    assert(files.count==1 && !errors);
    ModelFile *first=files.firstObject;
    assert(![first preview:-1].count && ![first mesh].count);
    assert([@"replaced" writeToURL:item atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    NSError *error=nil;
    assert(![first trash:&error] && error && [fm fileExistsAtPath:item.path]);
    ModelFile *second=[ModelFile scan:dir skipped:&errors].firstObject;
    assert([second trash:&error] && ![fm fileExistsAtPath:item.path]);
    NSLog(@"Passed stale file, symlink, corrupt archive and disposable Trash checks");
    [fm removeItemAtURL:dir error:nil];
}
