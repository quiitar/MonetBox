package com.leadaxe.lxbox.theme;

import org.junit.Test;

public final class ThemeBoundedInputTest {
    @Test public void exactLimitAndShortReads() { ThemeBoundedInputCases.exactLimitAndShortReads(); }
    @Test public void oversizedStopsImmediately() { ThemeBoundedInputCases.oversizedStopsImmediately(); }
    @Test public void emptyErrorAndZeroRead() { ThemeBoundedInputCases.emptyErrorAndZeroRead(); }
    @Test public void interruptedFailsClosed() { ThemeBoundedInputCases.interruptedFailsClosed(); }
}
