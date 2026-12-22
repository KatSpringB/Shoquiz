import json
import random
import os

def load_quiz(file_path):
    try:
        with open(file_path, "r", encoding="utf-8") as file:
            return json.load(file)
    except (FileNotFoundError, json.JSONDecodeError):
        print("❌ Error: Invalid or missing shoquiz file.")
        return None

def run_quiz(quiz_data):
    title = quiz_data.get("title", "Untitled Quiz")
    questions = quiz_data.get("questions", {})

    mistakes = {}

    print(f"\n {title} \n")
    
    roots = list(questions.keys())
    random.shuffle(roots)

    for root in roots:
        question_data = questions[root]
        prompt = random.choice(question_data["prompts"])  # Random prompt
        correct_answers = set(ans.lower() for ans in question_data["answers"])

        user_answer = input(f"{prompt} ").strip().lower()
        if user_answer in correct_answers:
            print("✔ Correct!\n")
        else:
            mistakes[root] = (user_answer, ", ".join(correct_answers))
            print("✖ Incorrect.\n")

    if mistakes:
        print("\n❌ Mistakes Review ❌")
        for root, (user_answer, correct_answers) in mistakes.items():
            print(f"{root}: You said '{user_answer}', but correct answers are: {correct_answers}.")

    print("\n Quiz Complete!")
    input("\nPress Enter to return to the launcher...")

def select_quiz():
    quizzes = [f for f in os.listdir() if f.endswith(".shoquiz")]

    if not quizzes:
        print("❌ No .shoquiz files found!")
        return None

    print("\n Available Quizzes:")
    for i, quiz in enumerate(quizzes, start=1):
        print(f"{i}. {quiz}")

    choice = input("\nEnter quiz number: ").strip()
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
            run_quiz(quiz_data)