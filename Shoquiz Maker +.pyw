import json
import tkinter as tk
from tkinter import messagebox, filedialog, simpledialog
import xml.etree.ElementTree as ET

class ShoQuizMaker:
    def __init__(self, root):
        self.root = root
        self.root.title("ShoQuiz Maker +")

        self.data = {"title": "New ShoQuiz", "questions": {}}

        # UI Elements
        self.title_label = tk.Label(root, text="ShoQuiz Title:")
        self.title_label.grid(row=0, column=0, padx=5, pady=5, sticky="w")
        self.title_entry = tk.Entry(root, width=40)
        self.title_entry.grid(row=0, column=1, padx=5, pady=5, sticky="w")

        self.shoresh_label = tk.Label(root, text="Term:")
        self.shoresh_label.grid(row=1, column=0, padx=5, pady=5, sticky="w")
        self.shoresh_entry = tk.Entry(root, width=40)
        self.shoresh_entry.grid(row=1, column=1, padx=5, pady=5, sticky="w")

        self.prompt_label = tk.Label(root, text="Prompt:")
        self.prompt_label.grid(row=2, column=0, padx=5, pady=5, sticky="w")
        self.prompt_entry = tk.Entry(root, width=40)
        self.prompt_entry.grid(row=2, column=1, padx=5, pady=5, sticky="w")

        self.answer_label = tk.Label(root, text="Answer:")
        self.answer_label.grid(row=3, column=0, padx=5, pady=5, sticky="w")
        self.answer_entry = tk.Entry(root, width=40)
        self.answer_entry.grid(row=3, column=1, padx=5, pady=5, sticky="w")

        self.add_edit_button = tk.Button(root, text="Add / Edit Term", command=self.add_or_edit_term)
        self.add_edit_button.grid(row=4, column=0, columnspan=2, padx=5, pady=5)

        self.save_button = tk.Button(root, text="Save ShoQuiz", command=self.save_file)
        self.save_button.grid(row=5, column=0, padx=5, pady=5)

        self.load_button = tk.Button(root, text="Load ShoQuiz", command=self.load_file)
        self.load_button.grid(row=5, column=1, padx=5, pady=5)

        self.convert_button = tk.Button(root, text="Convert QTI → ShoQuiz", command=self.convert_qti)
        self.convert_button.grid(row=6, column=0, columnspan=2, padx=5, pady=5)

        self.quit_button = tk.Button(root, text="Exit", command=root.quit)
        self.quit_button.grid(row=7, column=0, columnspan=2, padx=5, pady=5)

    def add_or_edit_term(self):
        """Add or edit a term."""
        shoresh = self.shoresh_entry.get().strip()
        prompt = self.prompt_entry.get().strip()
        answer = self.answer_entry.get().strip()

        if not shoresh or not prompt or not answer:
            messagebox.showwarning("Incomplete", "Please enter a Term, Prompt, and Answer.")
            return

        if shoresh not in self.data["questions"]:
            self.data["questions"][shoresh] = {"prompts": [], "answers": []}

        self.data["questions"][shoresh]["prompts"].append(prompt)
        self.data["questions"][shoresh]["answers"].append(answer)
        messagebox.showinfo("Saved", f"Updated term: {shoresh}")

        self.shoresh_entry.delete(0, tk.END)
        self.prompt_entry.delete(0, tk.END)
        self.answer_entry.delete(0, tk.END)

    def save_file(self):
        filename = filedialog.asksaveasfilename(defaultextension=".shoquiz", filetypes=[("Shoquiz Files", "*.shoquiz")])
        if filename:
            self.data["title"] = self.title_entry.get().strip() or "Untitled ShoQuiz"
            with open(filename, "w", encoding="utf-8") as f:
                json.dump(self.data, f, indent=4, ensure_ascii=False)
            messagebox.showinfo("Saved", f"Saved as {filename}")

    def load_file(self):
        filename = filedialog.askopenfilename(filetypes=[("Shoquiz Files", "*.shoquiz")])
        if not filename:
            return
        try:
            with open(filename, "r", encoding="utf-8") as f:
                self.data = json.load(f)
            self.title_entry.delete(0, tk.END)
            self.title_entry.insert(0, self.data.get("title", ""))
            messagebox.showinfo("Loaded", f"Loaded {filename}")
        except Exception as e:
            messagebox.showerror("Error", str(e))

    def convert_qti(self):
        """Convert selected QTI XML files to a ShoQuiz."""
        files = filedialog.askopenfilenames(title="Select QTI XML Files", filetypes=[("XML Files", "*.xml")])
        if not files:
            return

        qti_data = {"title": "Imported QTI", "questions": {}}

        for f in files:
            try:
                tree = ET.parse(f)
                root = tree.getroot()

                # Try to extract a readable title/term
                shoresh = root.findtext(".//{*}prompt") or os.path.basename(f)
                shoresh = shoresh.strip() if shoresh else os.path.basename(f)

                prompts = []
                answers = []

                # Extract question text
                for prompt in root.findall(".//{*}prompt"):
                    if prompt.text:
                        prompts.append(prompt.text.strip())

                # Extract answers
                for correct in root.findall(".//{*}correctResponse//{*}value"):
                    if correct.text:
                        answers.append(correct.text.strip())

                if shoresh and (prompts or answers):
                    qti_data["questions"][shoresh] = {
                        "prompts": prompts or ["(no prompt)"],
                        "answers": answers or ["(no answer)"],
                    }

            except Exception as e:
                messagebox.showwarning("Parse Error", f"Failed to parse {f}:\n{e}")

        if not qti_data["questions"]:
            messagebox.showwarning("No Questions", "No valid QTI data found.")
            return

        filename = filedialog.asksaveasfilename(defaultextension=".shoquiz", filetypes=[("Shoquiz Files", "*.shoquiz")])
        if not filename:
            return

        with open(filename, "w", encoding="utf-8") as f:
            json.dump(qti_data, f, indent=4, ensure_ascii=False)

        messagebox.showinfo("Done", f"Converted {len(qti_data['questions'])} items to {filename}")

if __name__ == "__main__":
    root = tk.Tk()
    app = ShoQuizMaker(root)
    root.mainloop()