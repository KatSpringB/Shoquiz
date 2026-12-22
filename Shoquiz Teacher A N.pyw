import json
import tkinter as tk
from tkinter import filedialog, messagebox
import xml.etree.ElementTree as ET
import os

class ShoQuizMakerN:
    def __init__(self, root):
        self.root = root
        self.root.title("ShoQuiz Teacher A N")

        self.data = {"title": "New ShoQuizN", "questions": {}}
        self.current_type = tk.StringVar(value="typed")

        # --- UI Layout ---
        self.title_label = tk.Label(root, text="ShoQuizN Title:")
        self.title_label.grid(row=0, column=0, padx=5, pady=5, sticky="w")
        self.title_entry = tk.Entry(root, width=40)
        self.title_entry.grid(row=0, column=1, padx=5, pady=5, sticky="w")

        self.type_label = tk.Label(root, text="Question Type:")
        self.type_label.grid(row=1, column=0, padx=5, pady=5, sticky="w")
        self.type_dropdown = tk.OptionMenu(root, self.current_type, "typed", "2choice")
        self.type_dropdown.grid(row=1, column=1, padx=5, pady=5, sticky="w")

        self.term_label = tk.Label(root, text="Term:")
        self.term_label.grid(row=2, column=0, padx=5, pady=5, sticky="w")
        self.term_entry = tk.Entry(root, width=40)
        self.term_entry.grid(row=2, column=1, padx=5, pady=5, sticky="w")

        self.prompt_label = tk.Label(root, text="Prompts (comma-separated):")
        self.prompt_label.grid(row=3, column=0, padx=5, pady=5, sticky="w")
        self.prompt_entry = tk.Entry(root, width=40)
        self.prompt_entry.grid(row=3, column=1, padx=5, pady=5, sticky="w")

        self.answer_label = tk.Label(root, text="Answers (comma-separated):")
        self.answer_label.grid(row=4, column=0, padx=5, pady=5, sticky="w")
        self.answer_entry = tk.Entry(root, width=40)
        self.answer_entry.grid(row=4, column=1, padx=5, pady=5, sticky="w")

        self.wrong_label = tk.Label(root, text="Wrong Answers (comma-separated):")
        self.wrong_label.grid(row=5, column=0, padx=5, pady=5, sticky="w")
        self.wrong_entry = tk.Entry(root, width=40)
        self.wrong_entry.grid(row=5, column=1, padx=5, pady=5, sticky="w")

        # Hide wrong answers unless 2choice is selected
        self.current_type.trace_add("write", self.update_type_visibility)
        self.update_type_visibility()

        self.add_button = tk.Button(root, text="Add / Edit Term", command=self.add_or_edit_question)
        self.add_button.grid(row=6, column=0, columnspan=2, padx=5, pady=5)

        self.question_listbox = tk.Listbox(root, width=55, height=10)
        self.question_listbox.grid(row=7, column=0, columnspan=2, padx=5, pady=5)
        self.question_listbox.bind("<<ListboxSelect>>", self.load_selected_question)

        self.import_qti_button = tk.Button(root, text="Import QTI XML", command=self.import_qti)
        self.import_qti_button.grid(row=8, column=0, columnspan=2, padx=5, pady=5)

        self.save_button = tk.Button(root, text="Save ShoQuizN", command=self.save_file)
        self.save_button.grid(row=9, column=0, padx=5, pady=5)

        self.load_button = tk.Button(root, text="Load ShoQuizN", command=self.load_file)
        self.load_button.grid(row=9, column=1, padx=5, pady=5)

        self.quit_button = tk.Button(root, text="Exit", command=root.quit)
        self.quit_button.grid(row=10, column=0, columnspan=2, padx=5, pady=5)

    def update_type_visibility(self, *_):
        if self.current_type.get() == "2choice":
            self.wrong_label.grid()
            self.wrong_entry.grid()
        else:
            self.wrong_label.grid_remove()
            self.wrong_entry.grid_remove()

    def add_or_edit_question(self):
        term = self.term_entry.get().strip()
        prompts = [p.strip() for p in self.prompt_entry.get().split(",") if p.strip()]
        answers = [a.strip() for a in self.answer_entry.get().split(",") if a.strip()]
        wrongs = [w.strip() for w in self.wrong_entry.get().split(",") if w.strip()]

        if not term or not prompts or not answers:
            messagebox.showwarning("Missing Info", "Please fill in Term, Prompts, and Answers.")
            return

        qtype = self.current_type.get()
        if qtype == "typed":
            question_data = {"type": "typed", "prompts": prompts, "answers": answers}
        else:
            question_data = {
                "type": "2choice",
                "prompts": prompts,
                "checkanswers": answers,
                "wronganswers": wrongs
            }

        self.data["questions"][term] = question_data
        self.refresh_question_list()
        self.clear_inputs()
        messagebox.showinfo("Saved", f"Saved term: {term}")

    def load_selected_question(self, event):
        if not self.question_listbox.curselection():
            return
        index = self.question_listbox.curselection()[0]
        term = list(self.data["questions"].keys())[index]
        q = self.data["questions"][term]

        self.term_entry.delete(0, tk.END)
        self.term_entry.insert(0, term)
        self.prompt_entry.delete(0, tk.END)
        self.prompt_entry.insert(0, ", ".join(q.get("prompts", [])))
        self.current_type.set(q.get("type", "typed"))

        if q["type"] == "typed":
            self.answer_entry.delete(0, tk.END)
            self.answer_entry.insert(0, ", ".join(q.get("answers", [])))
            self.wrong_entry.delete(0, tk.END)
        else:
            self.answer_entry.delete(0, tk.END)
            self.answer_entry.insert(0, ", ".join(q.get("checkanswers", [])))
            self.wrong_entry.delete(0, tk.END)
            self.wrong_entry.insert(0, ", ".join(q.get("wronganswers", [])))

        self.update_type_visibility()

    def refresh_question_list(self):
        self.question_listbox.delete(0, tk.END)
        for term in self.data["questions"]:
            self.question_listbox.insert(tk.END, term)

    def clear_inputs(self):
        self.term_entry.delete(0, tk.END)
        self.prompt_entry.delete(0, tk.END)
        self.answer_entry.delete(0, tk.END)
        self.wrong_entry.delete(0, tk.END)

    def save_file(self):
        filename = filedialog.asksaveasfilename(defaultextension=".shoquizstudentn", filetypes=[("ShoQuiz Student Native data", "*.shoquizstudentn")])
        if filename:
            self.data["title"] = self.title_entry.get().strip() or "Untitled ShoQuizN"
            with open(filename, "w", encoding="utf-8") as f:
                json.dump(self.data, f, indent=4, ensure_ascii=False)
            messagebox.showinfo("Saved", f"Saved as {filename}")

    def load_file(self):
        filename = filedialog.askopenfilename(filetypes=[("ShoQuiz Student Native data", "*.shoquizstudentn")])
        if not filename:
            return
        try:
            with open(filename, "r", encoding="utf-8") as f:
                self.data = json.load(f)
            self.title_entry.delete(0, tk.END)
            self.title_entry.insert(0, self.data.get("title", ""))
            self.refresh_question_list()
            messagebox.showinfo("Loaded", f"Loaded {filename}")
        except Exception as e:
            messagebox.showerror("Error", str(e))

    def import_qti(self):
        files = filedialog.askopenfilenames(title="Select QTI XML Files", filetypes=[("XML Files", "*.xml")])
        if not files:
            return

        imported = 0
        ns = {'qti': 'http://www.imsglobal.org/xsd/imsqti_v2p1'}

        for f in files:
            try:
                tree = ET.parse(f)
                root = tree.getroot()

                term = root.attrib.get("title") or root.attrib.get("identifier") or "Untitled"
                prompt_el = root.find(".//qti:prompt", ns)
                if prompt_el is not None:
                    prompt_text = "".join(prompt_el.itertext()).strip()
                else:
                    item_body = root.find(".//qti:itemBody", ns)
                    prompt_text = "".join(item_body.itertext()).strip() if item_body is not None else "No prompt"

                choices = []
                for choice in root.findall(".//qti:simpleChoice", ns):
                    choice_text = "".join(choice.itertext()).strip()
                    if choice_text:
                        choices.append(choice_text)

                correct_id_el = root.find(".//qti:correctResponse/qti:value", ns)
                correct_identifier = correct_id_el.text if correct_id_el is not None else None
                correct_answer = None
                if correct_identifier:
                    for choice in root.findall(".//qti:simpleChoice", ns):
                        if choice.attrib.get("identifier") == correct_identifier:
                            correct_answer = "".join(choice.itertext()).strip()
                            break
                if not correct_answer and choices:
                    correct_answer = choices[0]

                self.data["questions"][term] = {
                    "type": "2choice",
                    "prompts": [prompt_text],
                    "checkanswers": [correct_answer],
                    "wronganswers": [c for c in choices if c != correct_answer]
                }
                imported += 1

            except Exception as e:
                messagebox.showwarning("Parse Error", f"Failed to parse {os.path.basename(f)}:\n{e}")

        if imported > 0:
            self.refresh_question_list()
            messagebox.showinfo("Imported", f"Imported {imported} QTI question(s).")
        else:
            messagebox.showwarning("No Questions Found", "No valid QTI questions found.")

if __name__ == "__main__":
    root = tk.Tk()
    app = ShoQuizMakerN(root)
    root.mainloop()