#import <Cocoa/Cocoa.h>

@interface ModelFile : NSObject
@property(readonly) NSURL *url;
@property(readonly) NSString *identifier;
@property(readonly) NSDictionary *info;
+ (NSArray<ModelFile *> *)scan:(NSURL *)folder skipped:(NSUInteger *)errors;
- (BOOL)isCurrent;
- (BOOL)trash:(NSError **)error;
- (NSDictionary *)preview:(int)index; // -1 for gallery
- (NSDictionary *)mesh;
@end
