#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
@interface P6QemuRunner : NSObject
+ (void)start:(NSString *)path arguments:(NSArray<NSString *> *)arguments completion:(void (^)(NSString *))completion;
@end
NS_ASSUME_NONNULL_END
