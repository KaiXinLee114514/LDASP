/*
 * Copyright (C) 2013 The Android Open Source Project
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *      http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

package com.android.terminal;

import android.app.Activity;
import android.content.Context;
import android.os.Bundle;
import android.view.View;
import android.view.inputmethod.InputMethodManager;

/**
 * LKAndroid terminal: single local {@link Terminal} session plus a compact
 * toolbar (ROOT button to switch into `su`, control keys, arrow keys and
 * soft keyboard toggle).
 */
public class TerminalActivity extends Activity {

    private Terminal mTerm;
    private TerminalView mTermView;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        setContentView(R.layout.activity);

        mTerm = new Terminal();
        mTermView = (TerminalView) findViewById(R.id.terminal);
        mTermView.setTerminal(mTerm);
        mTerm.start();

        final int[] ids = new int[] {
            R.id.btn_root, R.id.btn_esc, R.id.btn_tab, R.id.btn_ctrl_c, R.id.btn_ctrl_d,
            R.id.btn_left, R.id.btn_up, R.id.btn_down, R.id.btn_right, R.id.btn_kbd,
        };
        for (int id : ids) {
            final View b = findViewById(id);
            if (b != null) {
                b.setOnClickListener(mButtonListener);
            }
        }

        mTermView.requestFocus();
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (mTermView != null) {
            mTermView.requestFocus();
        }
    }

    @Override
    protected void onDestroy() {
        if (mTermView != null) {
            mTermView.setTerminal(null);
        }
        super.onDestroy();
    }

    private final View.OnClickListener mButtonListener = new View.OnClickListener() {
        @Override
        public void onClick(View v) {
            final int id = v.getId();
            if (id == R.id.btn_kbd) {
                mTermView.requestFocus();
                final InputMethodManager imm = (InputMethodManager) getSystemService(
                        Context.INPUT_METHOD_SERVICE);
                if (imm != null) {
                    imm.showSoftInput(mTermView, InputMethodManager.SHOW_IMPLICIT);
                }
                return;
            }

            final String s;
            if (id == R.id.btn_root) {
                // Launch `su` (Magisk): a root shell after granting in the
                // Magisk app. On a root shell, pressing it again is a no-op.
                s = "su\r";
            } else if (id == R.id.btn_esc) {
                s = "\u001b";
            } else if (id == R.id.btn_tab) {
                s = "\t";
            } else if (id == R.id.btn_ctrl_c) {
                s = "\u0003";
            } else if (id == R.id.btn_ctrl_d) {
                s = "\u0004";
            } else if (id == R.id.btn_left) {
                s = "\u001b[D";
            } else if (id == R.id.btn_up) {
                s = "\u001b[A";
            } else if (id == R.id.btn_down) {
                s = "\u001b[B";
            } else if (id == R.id.btn_right) {
                s = "\u001b[C";
            } else {
                return;
            }

            if (mTerm != null) {
                mTerm.sendRaw(s);
            }
            mTermView.requestFocus();
        }
    };
}
