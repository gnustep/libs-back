# GNUstep Haiku window server. See COPYING.LIB for licensing.
PACKAGE_NAME = gnustep-back
GNUSTEP_LOCAL_ADDITIONAL_MAKEFILES=../../back.make
include $(GNUSTEP_MAKEFILES)/common.make
include ../../config.make
SUBPROJECT_NAME=haiku
haiku_OBJC_FILES = HaikuServer.m
haiku_CC_FILES = HaikuBridge.cpp
ADDITIONAL_CPPFLAGS += -Wall $(CONFIG_SYSTEM_DEFS)
ADDITIONAL_CCFLAGS += -std=gnu++11
ADDITIONAL_INCLUDE_DIRS += -I../../Headers -I../$(GNUSTEP_TARGET_DIR) $(GRAPHIC_CFLAGS)
include $(GNUSTEP_MAKEFILES)/subproject.make
