import json
import tkinter as tk
from tkinter import filedialog, messagebox
import os

class ShoQuizToTI84:
    def __init__(self, root):
        self.root = root
        self.root.title("StudyCalc M")

        self.label = tk.Label(root, text="Select a ShoQuizN (.shoquizn) file:")
        self.label.grid(row=0, column=0, padx=5, pady=5, sticky="w")

        self.select_button = tk.Button(root, text="Select File", command=self.select_file)
        self.select_button.grid(row=0, column=1, padx=5, pady=5, sticky="w")

        self.convert_button = tk.Button(root, text="Convert to StudyCalc PRGM", command=self.convert_file)
        self.convert_button.grid(row=1, column=0, columnspan=2, padx=5, pady=5)

        self.filepath = None
        self.data = None

    def select_file(self):
        self.filepath = filedialog.askopenfilename(filetypes=[("ShoQuizN files", "*.shoquizn")])
        if not self.filepath:
            return
        try:
            with open(self.filepath, "r", encoding="utf-8") as f:
                self.data = json.load(f)
            messagebox.showinfo("Loaded", f"Loaded {os.path.basename(self.filepath)}")
        except Exception as e:
            messagebox.showerror("Error", f"Failed to load file:\n{e}")
            self.filepath = None
            self.data = None

    def convert_file(self):
        if not self.data:
            messagebox.showwarning("No file", "Please select a ShoQuizN file first.")
            return

        save_path = filedialog.asksaveasfilename(defaultextension=".txt",
                                                 filetypes=[("Text File (Remember to turn into 8XP with TI-Connect)", "*.txt")])
        if not save_path:
            return

        try:
            ti_code = self.generate_ti_code()
            with open(save_path, "w", encoding="utf-8") as f:
                f.write(ti_code)
            messagebox.showinfo("Success", f"StudyCalc PRGM saved as {os.path.basename(save_path)}")
        except Exception as e:
            messagebox.showerror("Error", str(e))

    def generate_ti_code(self):
        """
        Converts ShoQuizN data into a StudyCalc PRGM.
        Each term becomes a menu option and shows definitions using two lines.
        Groups of 5 go into separate menus (like W1, W2, ...).
        """
        terms = list(self.data.get("questions", {}).keys())
        code_lines = ["Goto 10\n"]

        # Split terms into chunks of 5 for each menu
        chunks = [terms[i:i + 5] for i in range(0, len(terms), 5)]
        for menu_index, chunk in enumerate(chunks):
            menu_label = 10 + menu_index * 10
            code_lines.append(f"Lbl {menu_label}")
            menu_items = []
            for i, term in enumerate(chunk):
                lbl = menu_label + i + 1
                menu_items.append(f'"{term}",{lbl}')
            # Add "More" or "Back"
            if menu_index < len(chunks) - 1:
                menu_items.append(f'"More",{menu_label+10}')
            elif menu_index == len(chunks) - 1:
                menu_items.append(f'"Back",10')
            menu_str = ",".join(menu_items)
            code_lines.append(f'Menu("W{menu_index+1}",{menu_str})\n')

            # Create labels for each term
            for i, term in enumerate(chunk):
                lbl = menu_label + i + 1
                q = self.data["questions"][term]
                code_lines.append(f"Lbl {lbl}")
                code_lines.append("ClrHome")
                # Use first prompt line as first Disp, first answer line as second Disp
                prompts = q.get("prompts", ["No prompt"])
                answers = q.get("answers") or q.get("checkanswers") or ["No answer"]
                line1 = prompts[0] if prompts else "No prompt"
                line2 = answers[0] if answers else "No answer"
                code_lines.append(f'Disp "{line1}"')
                code_lines.append(f'Disp "{line2}"')
                code_lines.append("Pause ")
                code_lines.append(f"Goto {menu_label}\n")

        return "\n".join(code_lines)


if __name__ == "__main__":
    root = tk.Tk()
    app = ShoQuizToTI84(root)
    root.mainloop()