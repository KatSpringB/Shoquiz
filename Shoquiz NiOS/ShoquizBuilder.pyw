import tkinter as tk
from tkinter import ttk, messagebox
import subprocess
import threading
import os
import shutil

PROJECT_DIR = "/Users/usergeneric/Documents/squiz/Shoquiz NiOS"
PROJECT = os.path.join(PROJECT_DIR, "Shoquiz NiOS.xcodeproj")
ARCHIVE = os.path.join(PROJECT_DIR, "Shoquiz NiOS.xcarchive")
APP = os.path.join(
    ARCHIVE,
    "Products",
    "Applications",
    "Shoquiz NiOS.app"
)
PAYLOAD = os.path.join(PROJECT_DIR, "Payload")
IPA = os.path.join(PROJECT_DIR, "Shoquiz NiOS.ipa")
TIPA = os.path.join(PROJECT_DIR, "Shoquiz NiOS.tipa")


def run_command(command):
    process = subprocess.Popen(
        command,
        cwd=PROJECT_DIR,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1
    )

    for line in process.stdout:
        output_text.after(
            0,
            lambda line=line: append_output(line)
        )

    process.wait()

    if process.returncode != 0:
        raise RuntimeError(
            f"Command failed with exit code {process.returncode}"
        )


def archive_project():
    append_output("=== Building XCArchive ===\n\n")

    run_command([
        "xcodebuild",
        "archive",
        "-project", PROJECT,
        "-scheme", "Shoquiz NiOS",
        "-archivePath", ARCHIVE,
        "-configuration", "Release",
        "CODE_SIGN_IDENTITY=",
        "CODE_SIGNING_REQUIRED=NO",
        "CODE_SIGNING_ALLOWED=NO"
    ])


def make_ipa():
    append_output("\n=== Creating IPA ===\n\n")

    if os.path.exists(PAYLOAD):
        shutil.rmtree(PAYLOAD)

    if os.path.exists(IPA):
        os.remove(IPA)

    os.makedirs(PAYLOAD)

    shutil.copytree(
        APP,
        os.path.join(PAYLOAD, "Shoquiz NiOS.app")
    )

    run_command([
        "ditto",
        "-c",
        "-k",
        "--sequesterRsrc",
        "--keepParent",
        "Payload",
        "Shoquiz NiOS.ipa"
    ])

    shutil.rmtree(PAYLOAD)

    append_output("\nIPA created successfully.\n")


def make_tipa():
    append_output("\n=== Creating TIPA ===\n\n")

    if os.path.exists(TIPA):
        os.remove(TIPA)

    shutil.copy2(IPA, TIPA)

    append_output("TIPA created successfully.\n")


def build():
    selected = build_type.get()

    start_button.config(state="disabled")
    output_text.delete("1.0", tk.END)

    def worker():
        try:
            archive_project()

            if selected in ("ipa", "tipa"):
                make_ipa()

            if selected == "tipa":
                make_tipa()

            if selected == "xcarchive":
                append_output("\nXCArchive created successfully.\n")

            append_output("\n=== DONE ===\n")

            root.after(
                0,
                lambda: messagebox.showinfo(
                    "Build Complete",
                    f"{selected.upper()} build completed successfully."
                )
            )

        except Exception as e:
            append_output(f"\nERROR:\n{e}\n")

            root.after(
                0,
                lambda: messagebox.showerror(
                    "Build Failed",
                    str(e)
                )
            )

        finally:
            root.after(
                0,
                lambda: start_button.config(state="normal")
            )

    threading.Thread(target=worker, daemon=True).start()


def append_output(text):
    output_text.insert(tk.END, text)
    output_text.see(tk.END)


# -----------------------------
# GUI
# -----------------------------

root = tk.Tk()
root.title("Shoquiz Builder")
root.geometry("650x500")
root.minsize(550, 400)

main = ttk.Frame(root, padding=20)
main.pack(fill="both", expand=True)

title = ttk.Label(
    main,
    text="Shoquiz Builder",
    font=("Helvetica", 22, "bold")
)
title.pack(anchor="w", pady=(0, 15))

ttk.Label(
    main,
    text="Build type:"
).pack(anchor="w")

build_type = tk.StringVar(value="tipa")

options = ttk.Frame(main)
options.pack(anchor="w", pady=(8, 15))

ttk.Radiobutton(
    options,
    text="XCArchive",
    variable=build_type,
    value="xcarchive"
).pack(side="left", padx=(0, 15))

ttk.Radiobutton(
    options,
    text="IPA",
    variable=build_type,
    value="ipa"
).pack(side="left", padx=(0, 15))

ttk.Radiobutton(
    options,
    text="TIPA",
    variable=build_type,
    value="tipa"
).pack(side="left")

start_button = ttk.Button(
    main,
    text="Start Build",
    command=build
)
start_button.pack(fill="x", pady=(0, 15))

ttk.Label(
    main,
    text="Build output:"
).pack(anchor="w")

output_frame = ttk.Frame(main)
output_frame.pack(fill="both", expand=True)

output_text = tk.Text(
    output_frame,
    wrap="none",
    font=("Menlo", 11)
)

scrollbar = ttk.Scrollbar(
    output_frame,
    orient="vertical",
    command=output_text.yview
)

output_text.configure(
    yscrollcommand=scrollbar.set
)

output_text.pack(
    side="left",
    fill="both",
    expand=True
)

scrollbar.pack(
    side="right",
    fill="y"
)

root.mainloop()