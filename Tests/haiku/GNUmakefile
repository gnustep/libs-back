# Manual GNUstep application for exercising the Haiku back end.
include $(GNUSTEP_MAKEFILES)/common.make
APP_NAME = HaikuSmoke HaikuFocusCheck
HaikuSmoke_OBJC_FILES = smoke.m
HaikuFocusCheck_OBJC_FILES = focus.m

# Keep the standalone C++ checks available from the normal source checkout.
check-native::
	CXX="$(CXX)" sh ./check-native.sh

include $(GNUSTEP_MAKEFILES)/application.make
