#import "LivenessDetection.h"

#if __has_include(<LivenessDetection/LivenessDetection-Swift.h>)
#import <LivenessDetection/LivenessDetection-Swift.h>
#else
#import "LivenessDetection-Swift.h"
#endif

/// Thin TurboModule around LivenessChecker.swift.
@implementation LivenessDetection {
  LivenessChecker *_checker;
}

- (instancetype)init
{
  if (self = [super init]) {
    _checker = [LivenessChecker new];
  }
  return self;
}

/// JavaScript is reloading: nobody waits for the camera screen any more.
- (void)invalidate
{
  [_checker cancel];
}

- (NSNumber *)isAvailable
{
  return @(_checker.isAvailable);
}

- (NSString *)getCameraPermission
{
  return _checker.cameraPermission;
}

- (void)requestCameraPermission:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  [_checker requestCameraPermission:^(NSString *status) {
    resolve(status);
  } reject:^(NSString *code, NSString *message) {
    reject(code, message, nil);
  }];
}

/// Vision is part of iOS: there is nothing to download.
- (void)prepare:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  resolve(@YES);
}

- (void)start:(NSDictionary *)options resolve:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  __weak LivenessDetection *weakSelf = self;
  [_checker start:options
         progress:^(NSDictionary *event) {
           [weakSelf emitOnProgress:event];
         }
          resolve:^(NSDictionary *result) {
            resolve(result);
          }
           reject:^(NSString *code, NSString *message) {
             reject(code, message, nil);
           }];
}

- (void)cancel
{
  [_checker cancel];
}

- (void)clearPhotos:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  [_checker clearPhotos];
  resolve(nil);
}

- (std::shared_ptr<facebook::react::TurboModule>)getTurboModule:
    (const facebook::react::ObjCTurboModule::InitParams &)params
{
  return std::make_shared<facebook::react::NativeLivenessDetectionSpecJSI>(params);
}

+ (NSString *)moduleName
{
  return @"LivenessDetection";
}

@end
