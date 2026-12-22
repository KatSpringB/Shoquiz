import json
import os

def load_quiz(file_path):
    try:
        with open(file_path, "r", encoding="utf-8") as file:
            return json.load(file)
    except (FileNotFoundError, json.JSONDecodeError):
        print("❌ Error: Invalid or missing shoquiz file.")
        return None

def study(quiz_data):
    title = quiz_data.get("title", "Untitled Study Sheet")
    questions = quiz_data.get("questions", {})

    print(f"\n📖 {title} - Study Sheet 📖\n")
    
    for root, data in questions.items():
        print(f"{root}: {', '.join(data['answers'])}")

    input("\nPress Enter to return to the launcher...")

def select_quiz():
    quizzes = [f for f in os.listdir() if f.endswith(".shoquiz")]

    if not quizzes:
        print("❌ No .shoquiz files found!")
        return None

    print("\n Available Study Sheets:")
    for i, quiz in enumerate(quizzes, start=1):
        print(f"{i}. {quiz}")

    choice = input("\nEnter study sheet number: ").strip()
    if choice.isdigit():
        choice = int(choice)
        if 1 <= choice <= len(quizzes):
            return quizzes[choice - 1]

    print("❌ Invalid selection.")
    return None

if __name__ == "__main__":
    selected_quiz = select_quiz()
    if selected_quiz:
        quiz_data = load_quiz(selected_quiz)
        if quiz_data:
            study(quiz_data)