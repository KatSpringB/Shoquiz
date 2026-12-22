import json
import tkinter as tk
from tkinter import messagebox, filedialog, simpledialog

class ShoQuizMaker:
    def __init__(self, root):
        self.root = root
        self.root.title("ShoQuiz Teacher")

        self.data = {"title": "New ShoQuiz", "questions": {}}

        # UI Elements
        self.title_label = tk.Label(root, text="ShoQuiz Title:")
        self.title_label.grid(row=0, column=0, padx=5, pady=5, sticky="w")
        self.title_entry = tk.Entry(root, width=40)
        self.title_entry.grid(row=0, column=1, padx=5, pady=5, sticky="w")

        self.shoresh_label = tk.Label(root, text="Shoresh:")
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

        self.add_prompt_button = tk.Button(root, text="Add Prompt", command=self.add_prompt)
        self.add_prompt_button.grid(row=4, column=0, padx=5, pady=5)

        self.add_answer_button = tk.Button(root, text="Add Answer", command=self.add_answer)
        self.add_answer_button.grid(row=4, column=1, padx=5, pady=5)

        self.add_question_button = tk.Button(root, text="Add Shoresh", command=self.add_question)
        self.add_question_button.grid(row=5, column=0, columnspan=2, padx=5, pady=5)

        self.save_button = tk.Button(root, text="Save ShoQuiz", command=self.save_file)
        self.save_button.grid(row=6, column=0, padx=5, pady=5)

        self.load_button = tk.Button(root, text="Load ShoQuiz", command=self.load_file)
        self.load_button.grid(row=6, column=1, padx=5, pady=5)

        self.quit_button = tk.Button(root, text="Exit", command=root.quit)
        self.quit_button.grid(row=7, column=0, columnspan=2, padx=5, pady=5)

        self.current_prompts = []
        self.current_answers = []

    def add_prompt(self):
        """Adds a prompt to the current shoresh."""
        prompt = self.prompt_entry.get().strip()
        if prompt:
            self.current_prompts.append(prompt)
            messagebox.showinfo("Added", f"Prompt added: {prompt}")
            self.prompt_entry.delete(0, tk.END)

    def add_answer(self):
        """Adds an answer to the current shoresh."""
        answer = self.answer_entry.get().strip()
        if answer:
            self.current_answers.append(answer)
            messagebox.showinfo("Added", f"Answer added: {answer}")
            self.answer_entry.delete(0, tk.END)

    def add_question(self):
        """Adds the shoresh with its prompts and answers to the quiz."""
        shoresh = self.shoresh_entry.get().strip()
        if shoresh and self.current_prompts and self.current_answers:
            self.data["questions"][shoresh] = {
                "prompts": self.current_prompts,
                "answers": self.current_answers,
            }
            messagebox.showinfo("Shoresh Added", f"Added Shoresh: {shoresh}")

            # Reset fields
            self.shoresh_entry.delete(0, tk.END)
            self.current_prompts = []
            self.current_answers = []
        else:
            messagebox.showwarning("Incomplete", "Please enter a shoresh, prompts, and answers before adding.")

    def save_file(self):
        """Saves the shoquiz file."""
        filename = filedialog.asksaveasfilename(defaultextension=".shoquizstudent", filetypes=[("Studnet Quiz Data", "*.shoquizstudent")])
        if filename:
            self.data["title"] = self.title_entry.get().strip() or "Untitled ShoQuiz"
            with open(filename, "w", encoding="utf-8") as f:
                json.dump(self.data, f, indent=4, ensure_ascii=False)
            messagebox.showinfo("Saved", f"ShoQuiz saved as {filename}")

    def load_file(self):
        """Loads a ShoQuiz file."""
        filename = filedialog.askopenfilename(filetypes=[("Studnet Quiz Data", "*.shoquizstudent")])
        if filename:
            try:
                with open(filename, "r", encoding="utf-8") as f:
                    self.data = json.load(f)

                # Update title
                self.title_entry.delete(0, tk.END)
                self.title_entry.insert(0, self.data.get("title", ""))

                # Clear input fields
                self.shoresh_entry.delete(0, tk.END)
                self.prompt_entry.delete(0, tk.END)
                self.answer_entry.delete(0, tk.END)
                self.current_prompts = []
                self.current_answers = []

                messagebox.showinfo("Loaded", f"ShoQuiz loaded from {filename}")
            except Exception as e:
                messagebox.showerror("Error", f"Failed to load ShoQuiz file:\n{e}")

if __name__ == "__main__":
    root = tk.Tk()
    app = ShoQuizMaker(root)
    root.mainloop()